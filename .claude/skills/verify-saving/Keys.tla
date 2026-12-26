-------------------------------- MODULE Keys --------------------------------
(* How Tuck changes what its keys hold, one step on the disk at a time, with  *)
(* two copies running, a kill possible at every step, a disk that can be full *)
(* at every write, and a power cut at any moment. It follows Store.swift:     *)
(* `locked`, `make`, `perform`, `undo` and `open`.                            *)
(*                                                                            *)
(* Every guard in the code is a constant here. With all of them TRUE the      *)
(* promise holds. check.sh turns each off in turn and expects it to break.    *)
EXTENDS Integers, Sequences, FiniteSets, TLC

CONSTANTS Copies, Keys, Asks,
          Lock,       \* flock around every change
          Compare,    \* a change is refused when a key no longer holds what was seen
          Aside,      \* a text is written to another file and renamed into place
          Flush,      \* it is on the disk before it is renamed
          OneStep,    \* two keys trade in one rename instead of two writes
          RecordFirst,\* the record for undo is on the disk before the change
          Settle,     \* "saved" is said only after the folder is on the disk
          FillAside,  \* the first folder is filled under another name
          Marks       \* undo and redo first mark what a killed one did without marking it

None == "none"            \* an empty key
Half == "half"            \* a file that was only written in part
VARIABLES disk,           \* what each key's file holds, or "no folder" before the first start
          raw,            \* keys whose file isn't flushed yet
          tmp,            \* the file `new`
          filling,        \* the folder being filled for the first start
          past,           \* the folder states a power cut could bring back
          version, told,  \* number of changes made, and the last one the user was told about
          records,        \* the undo folder
          lock, pc, job, asked,
          made            \* every change that was asked for and got a record or was made: what all keys held before and after it

vars == <<disk, raw, tmp, filling, past, version, told, records, lock, pc, job, asked, made>>
NoFolder == [k \in Keys |-> "no folder"]
Empty == [k \in Keys |-> None]
Old == [k \in Keys |-> IF k = 1 THEN "old" ELSE None] \* the first Tuck's file
NoJob == [kind |-> "none", keys |-> {}, before |-> Empty, after |-> Empty, record |-> 0, version |-> 0]
Mix(new, ks) == [k \in Keys |-> IF k \in ks THEN new[k] ELSE disk[k]]
Holds(want, ks) == \A k \in ks: disk[k] = want[k]
Text(n) == ToString(n)

Init == /\ disk = NoFolder /\ raw = {} /\ tmp = None /\ filling = {} /\ past = {[v |-> 0, d |-> NoFolder]}
        /\ version = 0 /\ told = 0 /\ records = {} /\ lock = None
        /\ pc = [p \in Copies |-> "idle"] /\ job = [p \in Copies |-> NoJob] /\ asked = 0 /\ made = {}

Go(p, to) == pc' = [pc EXCEPT ![p] = to]
\* The disk changes in one step. Until it settles, a power cut can bring the state before it back.
Now(new) == /\ disk' = new /\ version' = version + 1 /\ past' = past \cup {[v |-> version + 1, d |-> new]}

----------------------------------------------------------------------------
(* The first start *)
Start(p) == /\ pc[p] = "idle" /\ disk = NoFolder /\ (Lock => lock = None)
            /\ lock' = p /\ filling' = {} /\ Go(p, "fill")
            /\ IF FillAside THEN UNCHANGED <<disk, version, past>> ELSE Now(Empty)
            /\ UNCHANGED <<raw, tmp, told, records, job, asked>>
Fill(p) == /\ pc[p] = "fill"
           /\ \E k \in {k \in Keys: Old[k] # None} \ filling:
                /\ filling' = filling \cup {k}
                /\ IF FillAside THEN UNCHANGED <<disk, version, past>> ELSE Now([disk EXCEPT ![k] = Old[k]])
           /\ UNCHANGED <<raw, tmp, told, records, lock, pc, job, asked>>
Filled(p) == /\ pc[p] = "fill" /\ filling = {k \in Keys: Old[k] # None}
             /\ IF ~FillAside \/ disk # NoFolder THEN UNCHANGED <<disk, version, past>> ELSE Now(Old)
             /\ lock' = None /\ Go(p, "idle")
             /\ UNCHANGED <<raw, tmp, filling, told, records, job, asked>>

----------------------------------------------------------------------------
(* A person asks for a change to what this copy shows them. *)
Ready(p) == pc[p] = "idle" /\ disk # NoFolder /\ asked < Asks
Ask(p, new) == /\ job' = [job EXCEPT ![p] = new] /\ asked' = asked + 1 /\ Go(p, "wait")
               /\ UNCHANGED <<disk, raw, tmp, filling, past, version, told, records, lock>>
Put(p) == Ready(p) /\ \E k \in Keys:
            Ask(p, [NoJob EXCEPT !.kind = "put", !.keys = {k}, !.before = disk, !.after = [disk EXCEPT ![k] = Text(asked + 1)]])
Remove(p) == Ready(p) /\ \E k \in Keys: disk[k] # None /\
            Ask(p, [NoJob EXCEPT !.kind = "remove", !.keys = {k}, !.before = disk, !.after = [disk EXCEPT ![k] = None]])
Trade(p) == Ready(p) /\ \E a, b \in Keys: a # b /\ disk[a] # None /\
            Ask(p, [NoJob EXCEPT !.kind = "trade", !.keys = {a, b}, !.before = disk, !.after = [disk EXCEPT ![a] = disk[b], ![b] = disk[a]]])
Undo(p) == Ready(p) /\ Ask(p, [NoJob EXCEPT !.kind = "undo"])
Redo(p) == Ready(p) /\ Ask(p, [NoJob EXCEPT !.kind = "redo"])

Back(p) == job[p].kind = "undo"
Take(p) == /\ pc[p] = "wait" /\ (Lock => lock = None) /\ lock' = p /\ tmp' = None
           /\ Go(p, IF job[p].kind \in {"undo", "redo"} THEN "finish" ELSE "compare")
           /\ UNCHANGED <<disk, raw, filling, past, version, told, records, job, asked>>
Leave(p) == lock' = (IF lock = p THEN None ELSE lock)
Refuse(p) == Leave(p) /\ Go(p, "idle") /\ job' = [job EXCEPT ![p] = NoJob]

DoCompare(p) == /\ pc[p] = "compare"
                /\ IF Compare /\ ~Holds(job[p].before, job[p].keys)
                   THEN Refuse(p) ELSE Go(p, "finish") /\ UNCHANGED <<lock, job>>
                /\ UNCHANGED <<disk, raw, tmp, filling, past, version, told, records, asked>>
Newest == IF records = {} THEN 0 ELSE CHOOSE n \in {r.n: r \in records}: \A r \in records: r.n <= n
Record(p) == /\ pc[p] = "record"
             /\ \/ /\ records' = records \cup {[n |-> Newest + 1, done |-> TRUE, keys |-> job[p].keys, before |-> job[p].before, after |-> job[p].after]}
                   /\ job' = [job EXCEPT ![p].record = Newest + 1]
                   /\ Go(p, IF RecordFirst THEN "write" ELSE "settle") /\ UNCHANGED lock
                \/ RecordFirst /\ Refuse(p) /\ UNCHANGED records \* the disk is full
             /\ UNCHANGED <<disk, raw, tmp, filling, past, version, told, asked>>

(* The records are in the order of the changes. Undo takes the last one that is done, redo the one right after that. *)
Last(rs) == IF \E r \in rs: r.done THEN CHOOSE r \in rs: r.done /\ \A o \in rs: o.done => o.n <= r.n ELSE [n |-> 0]
Next1(rs) == {r \in rs: r.n > Last(rs).n /\ \A o \in rs: o.n > Last(rs).n => o.n >= r.n}
Following(rs, redo) == IF redo THEN Next1(rs) ELSE {r \in rs: r.n = Last(rs).n}
(* One killed before may have changed the keys without marking its record, or made a record and no change. *)
Fixed(rs, isUndone) == LET r == Following(rs, isUndone) IN
    {IF o \in r /\ Holds(IF isUndone THEN o.after ELSE o.before, o.keys) THEN [o EXCEPT !.done = isUndone] ELSE o: o \in rs}
Redo1(p) == job[p].kind = "redo"
Finish(p) == /\ pc[p] \in {"finish", "finish again"}
             /\ records' = IF Marks THEN Fixed(records, IF pc[p] = "finish" THEN ~Redo1(p) ELSE Redo1(p)) ELSE records
             /\ Go(p, IF pc[p] = "finish" THEN "finish again" ELSE IF job[p].kind \in {"undo", "redo"} THEN "pick" ELSE IF RecordFirst THEN "record" ELSE "write")
             /\ UNCHANGED <<disk, raw, tmp, filling, past, version, told, lock, job, asked>>
Pick(p) == /\ pc[p] = "pick"
           /\ IF Following(records, Redo1(p)) = {} THEN Refuse(p)
              ELSE LET r == CHOOSE r \in Following(records, Redo1(p)): TRUE
                       before == IF Back(p) THEN r.after ELSE r.before
                       after == IF Back(p) THEN r.before ELSE r.after
                   IN IF Compare /\ ~Holds(before, r.keys) THEN Refuse(p)
                      ELSE /\ job' = [job EXCEPT ![p] = [@ EXCEPT !.keys = r.keys, !.before = before, !.after = after, !.record = r.n]]
                           /\ Go(p, "write") /\ UNCHANGED lock
           /\ UNCHANGED <<disk, raw, tmp, filling, past, version, told, records, asked>>

Single(p) == Cardinality(job[p].keys) = 1
Only(p) == CHOOSE k \in job[p].keys: TRUE
Writes(p) == Single(p) /\ job[p].after[Only(p)] # None
Write(p) == /\ pc[p] = "write"
            /\ IF ~Writes(p) THEN Go(p, "change") /\ UNCHANGED <<disk, raw, tmp, past, version, records, lock, job>>
               ELSE \/ /\ IF Aside THEN tmp' = Half /\ UNCHANGED <<disk, raw, past, version>>
                                   ELSE Now([disk EXCEPT ![Only(p)] = Half]) /\ UNCHANGED <<raw, tmp>>
                       /\ Go(p, "written") /\ UNCHANGED <<records, lock, job>>
                    \/ /\ Refuse(p) /\ tmp' = None \* the disk is full, so the record goes too
                       /\ records' = {r \in records: job[p].kind \in {"undo", "redo"} \/ r.n # job[p].record}
                       /\ UNCHANGED <<disk, raw, past, version>>
            /\ UNCHANGED <<filling, told, asked>>
Written(p) == /\ pc[p] = "written"
              /\ IF Aside THEN tmp' = job[p].after[Only(p)] /\ UNCHANGED <<disk, past, version>>
                          ELSE Now([disk EXCEPT ![Only(p)] = job[p].after[Only(p)]]) /\ UNCHANGED tmp
              /\ job' = [job EXCEPT ![p].version = version'] /\ Go(p, IF Aside THEN "change" ELSE "mark")
              /\ UNCHANGED <<raw, filling, told, records, lock, asked>>

(* The one step that counts *)
Change(p) ==
  /\ pc[p] = "change"
  /\ IF Writes(p) /\ (tmp = None \/ (job[p].before[Only(p)] = None /\ disk[Only(p)] # None))
     THEN Refuse(p) /\ UNCHANGED <<disk, raw, tmp, past, version>> \* RENAME_EXCL found a file, or `new` is gone
     ELSE /\ IF Writes(p) THEN Now([disk EXCEPT ![Only(p)] = tmp]) /\ tmp' = None
             ELSE IF Single(p) \/ OneStep THEN Now(Mix(job[p].after, job[p].keys)) /\ UNCHANGED tmp
             ELSE LET k == CHOOSE k \in job[p].keys: disk[k] # job[p].after[k]
                  IN Now([disk EXCEPT ![k] = job[p].after[k]]) /\ UNCHANGED tmp
          /\ raw' = (IF Writes(p) /\ ~Flush THEN raw \cup job[p].keys ELSE raw \ job[p].keys)
          /\ job' = [job EXCEPT ![p].version = version + 1] /\ UNCHANGED lock
          /\ Go(p, IF disk' = Mix(job[p].after, job[p].keys) \/ OneStep \/ Single(p) THEN "mark" ELSE "change")
  /\ UNCHANGED <<filling, told, records, asked>>
Mark(p) == /\ pc[p] = "mark"
           /\ IF job[p].kind \in {"undo", "redo"}
              THEN records' = {IF r.n = job[p].record THEN [r EXCEPT !.done = ~Back(p)] ELSE r: r \in records} /\ Go(p, "settle")
              ELSE UNCHANGED records /\ Go(p, IF RecordFirst THEN "settle" ELSE "record")
           /\ UNCHANGED <<disk, raw, tmp, filling, past, version, told, lock, job, asked>>
DoSettle(p) == /\ pc[p] = "settle"
               /\ past' = (IF Settle THEN {[v |-> version, d |-> disk]} ELSE past)
               /\ Go(p, "tell") /\ UNCHANGED <<disk, raw, tmp, filling, version, told, records, lock, job, asked>>
Tell(p) == /\ pc[p] = "tell" /\ Refuse(p)
           /\ told' = (IF job[p].version > told THEN job[p].version ELSE told)
           /\ records' = (IF job[p].kind \in {"undo", "redo"} THEN records ELSE {r \in records: r.done})
           /\ UNCHANGED <<disk, raw, tmp, filling, past, version, asked>>

----------------------------------------------------------------------------
Kill(p) == /\ pc[p] # "idle" /\ Refuse(p)
           /\ UNCHANGED <<disk, raw, tmp, filling, past, version, told, records, asked>>
PowerCut == /\ (Cardinality(past) > 1 \/ raw # {})
            /\ \E was \in past:
                 /\ disk' = [k \in Keys |-> IF k \in raw /\ was.d[k] = disk[k] THEN Half ELSE was.d[k]]
                 /\ past' = {[v |-> was.v, d |-> disk']} /\ version' = was.v
            /\ raw' = {} /\ tmp' = None /\ filling' = {} /\ lock' = None
            /\ pc' = [p \in Copies |-> "idle"] /\ job' = [p \in Copies |-> NoJob]
            /\ UNCHANGED <<told, records, asked>>

Step(p) == \/ Start(p) \/ Fill(p) \/ Filled(p) \/ Put(p) \/ Remove(p) \/ Trade(p) \/ Undo(p) \/ Redo(p)
           \/ Take(p) \/ DoCompare(p) \/ Record(p) \/ Finish(p) \/ Pick(p) \/ Write(p) \/ Written(p) \/ Change(p)
           \/ Mark(p) \/ DoSettle(p) \/ Tell(p) \/ Kill(p)
New(p) == job[p].kind \notin {"undo", "redo"} /\ ((pc[p] = "change" /\ pc'[p] # "idle" /\ disk' # disk) \/ (pc[p] = "record" /\ records' # records))
Next == /\ PowerCut \/ \E p \in Copies: Step(p)
        /\ made' = (IF \E p \in Copies: New(p) THEN made \cup {LET p == CHOOSE p \in Copies: New(p) IN <<disk, Mix(job[p].after, job[p].keys)>>} ELSE made)
Spec == Init /\ [][Next]_vars

----------------------------------------------------------------------------
(* The promise *)

\* No key ever holds part of a text.
Whole == \A k \in Keys: disk[k] # Half

\* What "saved" was said about would also survive a power cut.
Kept == \A was \in past: was.v >= told

\* A key changes only because someone asked for just that change while the key held what they saw,
\* and every text that leaves a key is in a record from which it can come back.
Asked(p) == /\ disk' = Mix(job[p].after, job[p].keys)
            /\ \A k \in job[p].keys: disk[k] = job[p].before[k]
            /\ \E r \in records: r.keys = job[p].keys /\ {r.before, r.after} = {job[p].before, job[p].after}
Arrives == disk = NoFolder /\ disk' = Old
Survives == disk = disk' \/ \E was \in past: was.d = disk'

\* Undo leads back to what all keys held before a change, and redo to what they held after it. Neither makes a mix that nobody asked for.
\* A change that was killed before it was made can still be made with redo.
InOrder == [][\A p \in Copies: (pc[p] = "change" /\ pc'[p] # "idle" /\ disk' # disk) => (Back(p) => <<disk', disk>> \in made) /\ (Redo1(p) => <<disk, disk'>> \in made)]_vars
OnlyAsked == [][disk' # disk => Arrives \/ (\E p \in Copies: pc[p] = "change" /\ Asked(p)) \/ (PowerCut /\ Survives)]_vars
=============================================================================
