from __future__ import annotations

from rpc_mgr.client import PalworldRPCController
from rpc_mgr.core import setup

from loguru import logger as log

if __name__ == "__main__":
    setup.setup_logging(
        log_level="DEBUG",
        colorize=True,
        add_error_file_logger=True,
        add_file_logger=True,
    )
    server_mgr = PalworldRPCController(container_name="palworld-server")
    server_mgr.shutdown_server(ignore_online=True)
