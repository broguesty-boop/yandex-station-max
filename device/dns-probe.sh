#!/system/bin/sh
echo "== proxy =="
settings get global http_proxy
settings get global global_http_proxy_host
settings get global global_http_proxy_port
echo "== netd networks =="
dumpsys connectivity 2>/dev/null | grep -E "NetworkAgentInfo\{|netId:" | head -10
echo "== netd dns =="
ndc resolver getnetdns 100 2>&1
echo "== nslookup usage =="
/vendor/xbin/nslookup 2>&1 | head -5
echo "== lookup via router dns =="
/vendor/xbin/nslookup rpc.alice.yandex.net 192.168.0.1 2>&1 | head -8
echo "== lookup via 1.1.1.1 =="
/vendor/xbin/nslookup rpc.alice.yandex.net 1.1.1.1 2>&1 | head -8
echo DONE
