"""device.py <port>: stands in for the device's pairing service. Accepts connections and hangs up."""
import socket
import sys
import threading


def answer(connection):
    with connection:
        connection.settimeout(2)
        try:
            connection.recv(4096)
        except OSError:
            pass


server = socket.create_server(("0.0.0.0", int(sys.argv[1])))
while True:
    connection, _ = server.accept()
    threading.Thread(target=answer, args=(connection,), daemon=True).start()
