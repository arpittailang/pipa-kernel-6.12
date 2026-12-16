#!/system/bin/sh
lshal 2>/dev/null | grep -iE 'composer|display' 
echo "== count of services:"
lshal 2>/dev/null | grep -cE '^[A-Z,?]+ +Y '
