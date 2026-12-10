#!/usr/bin/env python3
"""Kleiner FTP-Server nur für Tests: lauscht auf 127.0.0.1, Benutzer test / Passwort geheim.
Aufruf: ftp-testserver.py ORDNER PORT [anonym]"""
import os, shutil, socket, sys, threading, time

ROOT = os.path.realpath(sys.argv[1])


def session(conn):
    f = conn.makefile("rb")
    cwd, data, rnfr, user = "/", None, None, ""

    def send(text):
        conn.sendall((text + "\r\n").encode())

    def real(p):
        full = os.path.normpath(os.path.join("/", cwd, p)) if p else cwd
        return os.path.join(ROOT, full.lstrip("/"))

    send("220 Test")
    while True:
        line = f.readline()
        if not line:
            break
        cmd, _, arg = line.decode().rstrip("\r\n").partition(" ")
        cmd = cmd.upper()
        try:
            if cmd == "USER":
                user = arg; send("331 Passwort")
            elif cmd == "PASS":
                ok = (user, arg) == ("test", "geheim") or (sys.argv[3:] == ["anonym"] and user == "anonymous")
                send("230 OK" if ok else "530 Anmeldung abgelehnt")
            elif cmd == "PWD":
                send('257 "%s"' % cwd)
            elif cmd == "CWD":
                if os.path.isdir(real(arg)):
                    cwd = os.path.normpath(os.path.join(cwd, arg)); send("250 OK")
                else:
                    send("550 Nicht da")
            elif cmd == "TYPE":
                send("200 OK")
            elif cmd in ("EPSV", "PASV"):
                data = socket.socket(); data.bind(("127.0.0.1", 0)); data.listen(1)
                port = data.getsockname()[1]
                send("229 OK (|||%d|)" % port if cmd == "EPSV" else "227 OK (127,0,0,1,%d,%d)" % (port >> 8, port & 255))
            elif cmd in ("LIST", "NLST", "RETR", "STOR"):
                if cmd == "RETR" and not os.path.isfile(real(arg)):
                    send("550 Nicht da"); continue
                send("150 Los")
                d, _ = data.accept()
                if cmd == "STOR":
                    with open(real(arg), "wb") as out:
                        while True:
                            b = d.recv(65536)
                            if not b:
                                break
                            out.write(b)
                elif cmd == "RETR":
                    with open(real(arg), "rb") as src:
                        d.sendall(src.read())
                else:
                    for n in sorted(os.listdir(real(""))):
                        st = os.stat(os.path.join(real(""), n))
                        kind = "d" if os.path.isdir(os.path.join(real(""), n)) else "-"
                        d.sendall(("%srw-r--r-- 1 t t %d %s %s\r\n" % (kind, st.st_size, time.strftime("%b %d %H:%M", time.localtime(st.st_mtime)), n)).encode())
                d.close(); data.close(); send("226 Fertig")
            elif cmd == "SIZE":
                send("213 %d" % os.path.getsize(real(arg)))
            elif cmd == "MKD":
                os.mkdir(real(arg)); send('257 "%s"' % arg)
            elif cmd == "DELE":
                os.remove(real(arg)); send("250 OK")
            elif cmd == "RMD":
                os.rmdir(real(arg)); send("250 OK")
            elif cmd == "RNFR":
                rnfr = real(arg); send("350 Weiter")
            elif cmd == "RNTO":
                shutil.move(rnfr, real(arg)); send("250 OK")
            elif cmd == "QUIT":
                send("221 Ende"); break
            else:
                send("502 Unbekannt")
        except OSError as e:
            send("550 %s" % e.strerror)
    conn.close()


srv = socket.socket()
srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
srv.bind(("127.0.0.1", int(sys.argv[2])))
srv.listen(8)
while True:
    c, _ = srv.accept()
    threading.Thread(target=session, args=(c,), daemon=True).start()
