#!/bin/bash
set -eu
runuser -u www-data -- mysql --protocol=socket --socket=/run/mysqld/mysqld.sock -e 'SELECT id FROM tacacsgui.auth_user LIMIT 1' >/dev/null
python3 -c 'import urllib.request; urllib.request.urlopen("http://127.0.0.1:8080/auth/signin/", timeout=3).close()'
if [[ -f /usr/local/etc/tac_plus.cfg ]]; then
    /etc/init.d/tac_plus status >/dev/null
    pid=$(cat /run/tac_plus.pid)
    test "$(cat "/proc/$pid/comm")" = tac_plus
fi
