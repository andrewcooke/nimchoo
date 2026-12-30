S=/tmp/claude-1000/-home-andrew-nimchoo/5cc71d9f-74f7-4532-b67f-d1592800375c/scratchpad/webtest
export NCH_CACHE=$S/w/cache XDG_STATE_HOME=$S/w/state NCH_LOG= LIBS=$S/dl OUT=$S/o.png TMPDIR=$S/tmp; mkdir -p $TMPDIR
N="$S/nch --db $S/w/x.db --no-network"
cp $S/w/good.db $S/w/x.db; rm -f $S/w/x.db-*; export DB=$S/w/x.db
U=$($N map --start --port 0 | grep -m1 -o 'http[^ ]*'); PORT=$(echo $U | sed 's/.*localhost:\([0-9]*\).*/\1/')
unshare -Ur --uts sh -c "hostname localhost; exec node $S/$1 \"$U\""; C=$?; $N map --stop --port $PORT; exit $C
