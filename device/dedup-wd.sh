#!/system/bin/sh
# keep exactly one watchdog instance
PIDS=$(pgrep -f "wd2.sh")
COUNT=$(echo "$PIDS" | wc -w)
echo "before: $PIDS"
FIRST=""
for p in $PIDS; do
  if [ -z "$FIRST" ]; then FIRST=$p; else kill -9 $p 2>/dev/null; fi
done
echo "kept: $FIRST"
sleep 1
ps -A -o PID,ARGS | grep -E "wd2.sh" | grep -v grep
