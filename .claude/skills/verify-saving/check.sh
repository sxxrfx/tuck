#!/bin/zsh
# Checks the model of saving, then takes out each guard in turn and expects the promise to break. About a minute; DEEP=1 tries more.
#   check.sh [WORK FOLDER]    needs Java and tla2tools 1.7.4 ($TLA, or ~/.cache/tla/tla2tools-1.7.4.jar)
setopt no_bg_nice
here=${0:A:h} work=${1:-$(mktemp -d)} tla=${TLA:-$HOME/.cache/tla/tla2tools-1.7.4.jar}
guards=(Lock Compare Aside Flush OneStep RecordFirst Settle FillAside Marks Late)
mkdir -p $work
run() { # name, expected, copies, asks, the guard that is taken out
  local at=$work/$1; mkdir -p $at/states && cp $here/Keys.tla $at && cd $at
  { print -l "SPECIFICATION Spec" "CONSTANTS Copies = {$3} Keys = {1, 2} Asks = $4"
    for guard in $guards; do [[ $guard == $5 ]] && print "$guard = FALSE" || print "$guard = TRUE"; done
    print -l "INVARIANTS Whole Kept" "PROPERTIES OnlyAsked InOrder RedoStays" "CHECK_DEADLOCK FALSE"; } > Keys.cfg
  timeout ${LIMIT:-300} nice -n 10 java -XX:ActiveProcessorCount=2 -Xmx1200m -XX:+UseParallelGC -Djava.io.tmpdir=$at/states -cp $tla tlc2.TLC -workers 2 -metadir states Keys.tla > out 2>&1
  local found="stopped early, see $at/out" mark=ok
  grep -q "No error has been found" out && found=holds
  grep -qE "is violated|property .* violated" out && found="breaks: $(grep -oE '(Whole|Kept|OnlyAsked|InOrder|RedoStays)[a-z ]* violated' out | head -1)"
  [[ $found == $2* ]] || mark=WRONG
  print "$mark  $1: $found, $(grep -o '[0-9,]* distinct states' out | tail -1)"
  rm -rf states
}
{
  run "one copy, four changes" holds "\"a\"" $((4 + ${DEEP:-0})) "" &
  run "two copies, three changes" holds "\"a\", \"b\"" $((3 + ${DEEP:-0})) "" &
  wait
  for guard in $guards; do
    run "without $guard" breaks "\"a\", \"b\"" $([[ $guard == Marks ]] && print 3 || print 2) $guard &
    (( ++n % 3 )) || wait
  done
  wait
} | tee $work/result.txt
[[ $(grep -c '^ok' $work/result.txt) == 12 ]]
