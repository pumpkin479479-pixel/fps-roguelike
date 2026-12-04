#!/bin/sh
# マルチの確認: 同じ PC で 2 つ起動してつなぐ(--headless)。両方「失敗 0 件」なら OK
#   sh tests/net_check.sh   (godot コマンドの場所は GODOT=... で変えられる)
GODOT=${GODOT:-godot}
PORT=${PORT:-24777}
cd "$(dirname "$0")/.."
$GODOT --headless --path . res://scenes/armory.tscn -- --host --port=$PORT --name=ホスト --net-test=host > /tmp/net_host.log 2>&1 &
H=$!
sleep 1
$GODOT --headless --path . res://scenes/armory.tscn -- --join=127.0.0.1 --port=$PORT --name=参加者 --net-test=client > /tmp/net_client.log 2>&1 &
C=$!
wait $H; RH=$?
wait $C; RC=$?
grep -E "\[(OK|NG)\]|net_check|SCRIPT ERROR|ERROR" /tmp/net_host.log
grep -E "\[(OK|NG)\]|net_check|SCRIPT ERROR|ERROR" /tmp/net_client.log
# 途中参加: ホストはランの途中、参加者は拠点からつなぐ
$GODOT --headless --path . res://scenes/run.tscn -- --host --port=$PORT --run-seed=9 --name=ホスト --net-test=late_host > /tmp/net_host2.log 2>&1 &
H=$!
sleep 3
$GODOT --headless --path . res://scenes/armory.tscn -- --join=127.0.0.1 --port=$PORT --name=参加者 --net-test=late_client > /tmp/net_client2.log 2>&1 &
C=$!
wait $H; RH2=$?
wait $C; RC2=$?
grep -E "\[(OK|NG)\]|net_check|SCRIPT ERROR|ERROR" /tmp/net_host2.log
grep -E "\[(OK|NG)\]|net_check|SCRIPT ERROR|ERROR" /tmp/net_client2.log
[ $RH -eq 0 ] && [ $RC -eq 0 ] && [ $RH2 -eq 0 ] && [ $RC2 -eq 0 ]
