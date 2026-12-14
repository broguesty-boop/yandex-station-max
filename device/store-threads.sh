#!/system/bin/sh
pid=$(pidof com.yandex.devices.appstore)
echo "== pid $pid threads =="
for t in /proc/$pid/task/*; do
  tid=${t##*/}
  name=$(cat $t/comm 2>/dev/null)
  wchan=$(cat $t/wchan 2>/dev/null)
  state=$(awk '{print $3}' $t/stat 2>/dev/null)
  echo "$tid $state $wchan $name"
done
echo "== kernel stacks (interesting) =="
for t in /proc/$pid/task/*; do
  name=$(cat $t/comm 2>/dev/null)
  case "$name" in
    *OkHttp*|*grpc*|*Dispatcher*|*worker*|*Worker*|*pool*|*net*|*Net*|*http*|*Http*|*appstore*|*AppStore*|*Catalog*|*catalog*)
      echo "--- $name"
      cat $t/stack 2>/dev/null | head -8
      ;;
  esac
done
echo DONE
