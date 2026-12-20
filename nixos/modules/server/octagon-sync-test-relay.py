"""One socket-activated, raw TCP preflight connection; never terminates TLS."""

from selectors import DefaultSelector, EVENT_READ
import socket
import sys


def forward(client, host, port=443, interface="wg0"):
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as origin:
        # A bind error aborts before connect. This socket cannot fall back to
        # another interface when wg0 has no usable route or peer.
        origin.setsockopt(socket.SOL_SOCKET, socket.SO_BINDTODEVICE, interface.encode() + b"\0")
        origin.settimeout(3)
        origin.connect((host, port))
        origin.settimeout(5)
        client.settimeout(5)
        with DefaultSelector() as selector:
            selector.register(client, EVENT_READ, origin)
            selector.register(origin, EVENT_READ, client)
            while selector.get_map():
                events = selector.select(5)
                if not events:
                    return
                for key, _ in events:
                    data = key.fileobj.recv(32768)
                    if data:
                        key.data.sendall(data)
                    else:
                        selector.unregister(key.fileobj)
                        key.data.shutdown(socket.SHUT_WR)


if __name__ == "__main__":
    try:
        with socket.socket(fileno=0) as connection:
            forward(connection, sys.argv[1])
    except OSError as error:
        print(f"Octagon Sync test relay connection closed: {error.strerror or type(error).__name__}", file=sys.stderr)
        sys.exit(1)
