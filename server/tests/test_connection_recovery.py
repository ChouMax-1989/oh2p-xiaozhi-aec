"""A dead speaker connection must release the single server slot again.

The server serves one websocket at a time. Before the read timeout, a speaker
that lost power left its connection half-open forever and every reconnect
waited unaccepted in the listen queue (no start_recording, no audio, no wake).
"""
import asyncio
import json
import os
import unittest

import websockets
import open_xiaoai_server as extension

TIMEOUT_ENV = "OH2P_WS_READ_TIMEOUT_SECS"


class ConnectionRecovery(unittest.IsolatedAsyncioTestCase):
    async def test_silent_dead_connection_is_reaped_for_the_next_client(self):
        os.environ[TIMEOUT_ENV] = "3"
        server = asyncio.ensure_future(extension.start_server())
        stale = None
        live = None
        try:
            await asyncio.sleep(0.2)
            stale = await websockets.connect("ws://127.0.0.1:4399")
            # Powered-off speaker: the socket stays open but never sends
            # another frame or a close handshake.
            await asyncio.sleep(0.2)
            live = await websockets.connect("ws://127.0.0.1:4399")
            commands = []

            async def until_start_recording():
                while "start_recording" not in commands:
                    raw = await live.recv()
                    if isinstance(raw, str):
                        request = json.loads(raw).get("Request")
                        if request:
                            commands.append(request.get("command"))

            await asyncio.wait_for(until_start_recording(), timeout=15)
            self.assertIn("start_recording", commands)
        finally:
            os.environ.pop(TIMEOUT_ENV, None)
            for client in (live, stale):
                if client is not None:
                    try:
                        await client.close()
                    except Exception:
                        pass
            server.cancel()
            await asyncio.gather(server, return_exceptions=True)


if __name__ == "__main__":
    unittest.main()
