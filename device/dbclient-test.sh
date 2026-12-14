#!/system/bin/sh
echo "== uid before =="
id
echo "== dbclient test =="
/odm/bin/dropbearmulti dbclient -y -i /data/local/tmp/id_station -p 2222 root@127.0.0.1 "id; getenforce; hostname; echo DB_OK" 2>&1
echo "== exit=$? =="
