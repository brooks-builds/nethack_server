FROM debian:latest

RUN apt-get update && apt-get install -y build-essential libncurses-dev groff curl git autoconf libtool flex dialog bison libsqlite3-dev sqlite3 telnetd-ssl xinetd telnet locales && apt autoremove -y
RUN locale-gen en_US.UTF-8

WORKDIR /root
RUN git clone --branch NetHack-5.0.0_Released --depth 1 https://github.com/NetHack/NetHack.git
WORKDIR /root/NetHack/sys/unix
RUN sh setup.sh hints/linux.500
WORKDIR /root/NetHack
RUN make fetch-Lua
RUN make PREFIX=/ HACKDIR=/nethack all install

ENV CH=/opt/nethack/nethack.alt.org
WORKDIR /root
RUN git clone --depth 1 https://github.com/paxed/dgamelaunch.git
WORKDIR /root/dgamelaunch
RUN  ./autogen.sh --enable-sqlite --enable-shmem --with-config-file=$CH/etc/dgamelaunch.conf
RUN make CFLAGS="-g -O2 -Wall -Wno-unused -DNCURSES_WIDECHAR=1"
RUN for d in dgldir etc mail dev bin lib lib64 usr/lib usr/share/terminfo dgldir/userdata dgldir/inprogress-nh500; do mkdir -p "$CH/$d"; done
RUN cp -a /nethack "$CH/nethack"
RUN chown -R 5:60 "$CH/nethack"
RUN sed -i 's/^GREPPATH=/#GREPPATH=/' "$CH/nethack/sysconf"
RUN [ -f "$CH/nethack/sysconf" ] || touch "$CH/nethack/sysconf" 
RUN for lib in $(ldd /nethack/nethack | awk '{print $3}' | grep '^/'); do mkdir -p "$CH$(dirname "$lib")"; cp -L "$lib" "$CH$lib"; done
RUN LDSO=$(ldd /nethack/nethack | grep -o '/lib.*ld-linux[^ ]*') && \
  mkdir -p "$CH$(dirname "$LDSO")"; cp -L "$LDSO" "$CH$LDSO"
RUN cp -a /usr/share/terminfo/. "$CH/usr/share/terminfo/"
RUN if ! mknod "$CH/dev/urandom" c 1 9 2>/dev/null; then cp -a /dev/urandom "$CH/dev/"; fi
RUN mknod "$CH/dev/null" c 1 3 2>/dev/null || cp -a /dev/null "$CH/dev/"
RUN chmod 666 "$CH/dev/urandom" "$CH/dev/null"

WORKDIR /root/dgamelaunch
RUN cp dgamelaunch "$CH/dgamelaunch"
RUN chmod 4755 "$CH/dgamelaunch"
RUN cp examples/dgl_menu_main_anon.txt      "$CH/dgl_menu_main_anon.txt"
RUN cp examples/dgl_menu_main_user.txt      "$CH/dgl_menu_main_user.txt"
RUN cp examples/dgl_menu_watchmenu_help.txt "$CH/dgl_menu_watchmenu_help.txt"
RUN cp examples/dgl-banner                  "$CH/dgl-banner"
RUN cp dgl-default-rcfile                   "$CH/dgl-default-rcfile.nh500"
RUN cp virus                                "$CH/bin/virus"
RUN cp /etc/localtime                       "$CH/etc/localtime"
RUN chmod 644 "$CH"/dgl_menu_*.txt "$CH"/dgl-banner "$CH"/dgl-default-rcfile.nh500

WORKDIR /root/dgamelaunch
RUN sed -e 's#/nh343/var/save/#/nethack/save/#g' \
    -e 's#/nh343/nethack#/nethack/nethack#g' \
    -e 's#/nh343/#/nethack/#g' \
    -e 's#nh343rc#nh500rc#g' \
    -e 's#dgl-default-rcfile.nh343#dgl-default-rcfile.nh500#g' \
    -e 's#inprogress-nh343#inprogress-nh500#g' \
    -e 's#"NH343"#"NH500"#g' \
    -e 's#NetHack 3.4.3#NetHack 5.0.0#g' \
    examples/dgamelaunch.conf > "$CH/etc/dgamelaunch.conf"

RUN sqlite3 "$CH/dgldir/dgamelaunch.db" "create table dglusers (id integer primary key, username text, email text, env text, password text, flags integer);"

RUN chown -R 5:60 "$CH/dgldir" "$CH/mail"
RUN chown    5:60 "$CH/dgldir/dgamelaunch.db"

RUN cat > /etc/xinetd.d/dgl <<EOF
service telnet
{
    socket_type = stream
    protocol    = tcp
    wait        = no
    user        = root
    server      = /usr/sbin/in.telnetd
    server_args = -h -L $CH/dgamelaunch
    flags       = REUSE
}
EOF

EXPOSE 23

CMD ["/usr/sbin/xinetd", "-dontfork", "-filelog", "/tmp/xinetd.log", "-f", "/etc/xinetd.conf"]

