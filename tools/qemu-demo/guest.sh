#!/bin/sh
# Runs inside the QNX guest. run.sh parses the "exit" and DEMO-DONE lines.

one() {
  echo "=== first=$1 n=$2"
  if [ "$1" = producer ]; then
    producer "$2" & bg=$!
    sleep 1
    consumer; c=$?
    wait $bg; p=$?
  else
    consumer & bg=$!
    sleep 1
    producer "$2"; p=$?
    wait $bg; c=$?
  fi
  echo "exit producer=$p consumer=$c"
}

one producer 100000
one consumer 100000
one producer 1000000
one consumer 1000000
echo DEMO-DONE
