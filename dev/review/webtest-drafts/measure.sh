#!/bin/bash
# measure.sh NAME: build/nch-test on the copy of the database, in a Firefox of its own
S=$(cd $(dirname $0); pwd); export NCH_CACHE=$S/m/cache-$1 XDG_STATE_HOME=$S/m/state NCH_LOG= LIBS=$S/dl OUT=$S/$1 TMPDIR=$S/m/tmp; mkdir -p $TMPDIR
cp /home/andrew/nimchoo/build/nch-test $S/m/nch-$1; N="$S/m/nch-$1 --db $S/m/x.db --no-network"
U=$($N map --start --port 0 | grep -m1 -o 'http[^ ]*'); PORT=$(echo $U | sed 's/.*localhost:\([0-9]*\).*/\1/')
timeout 170 unshare -Ur --uts sh -c "hostname localhost; exec node $S/measure.mjs \"$U\""; $N map --stop --port $PORT >/dev/null
