# Loopback server: sends the given hex pieces with a delay between them, then closes.
# usage: srv_pieces.py PORT DELAY hex1 hex2 ...
import socket, sys, time
port = int(sys.argv[1]); delay = float(sys.argv[2]); pieces = [bytes.fromhex("" if h == "-" else h) for h in sys.argv[3:]]
s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("127.0.0.1", port)); s.listen(1)
print("ready", flush=True)
c, _ = s.accept()
c.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
for i, p in enumerate(pieces):
    if i: time.sleep(delay)
    c.sendall(p)
time.sleep(delay)
c.close(); s.close()
