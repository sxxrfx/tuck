-------------------------------- MODULE Keys --------------------------------
(* How Tuck changes what its keys hold, one step on the disk at a time, with  *)
(* two copies running, a kill possible at every step, a disk that can be full *)
(* at every write, and a power cut at any moment. It follows Store.swift:     *)
(* `locked`, `tidyRecords`, `make`, `perform`, `undo` and `open`.             *)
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
          Marks,      \* a record says that its change is going on, so the next copy finds out whether it happened
          Late        \* what was taken back is forgotten only after a newer change was made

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
           /\ Go(p, "tidy")
           /\ UNCHANGED <<disk, raw, filling, past, version, told, records, job, asked>>
Leave(p) == lock' = (IF lock = p THEN None ELSE lock)
Refuse(p) == Leave(p) /\ Go(p, "idle") /\ job' = [job EXCEPT ![p] = NoJob]

DoCompare(p) == /\ pc[p] = "compare"
                /\ IF Compare /\ ~Holds(job[p].before, job[p].keys)
                   THEN Refuse(p) ELSE Go(p, IF RecordFirst THEN "record" ELSE "write") /\ UNCHANGED <<lock, job>>
                /\ UNCHANGED <<disk, raw, tmp, filling, past, version, told, records, asked>>
Newest == IF records = {} THEN 0 ELSE CHOOSE n \in {r.n: r \in records}: \A r \in records: r.n <= n
Record(p) == /\ pc[p] = "record"
             /\ \/ /\ records' = records \cup {[n |-> Newest + 1, state |-> IF Marks /\ RecordFirst THEN "now" ELSE "done", keys |-> job[p].keys, before |-> job[p].before, after |-> job[p].after]}
                   /\ job' = [job EXCEPT ![p].record = Newest + 1]
                   /\ Go(p, IF RecordFirst THEN "write" ELSE "tell") /\ UNCHANGED lock
                \/ RecordFirst /\ Refuse(p) /\ UNCHANGED records \* the disk is full
             /\ UNCHANGED <<disk, raw, tmp, filling, past, version, told, asked>>

Marked(p, state) == {IF r.n = job[p].record THEN [r EXCEPT !.state = state] ELSE r: r \in records}
(* A copy may have been killed while the keys changed. The record says so, and its keys say whether they did.  *)
(* A new change that never happened goes when others before it were taken back, as it would stand between them. *)
Happened(r) == IF r.state = "now" THEN [r EXCEPT !.state = IF Holds(r.before, r.keys) THEN "undone" ELSE "done"] ELSE r
Between(r) == r.state = "now" /\ Holds(r.before, r.keys) /\ \E o \in records: o.state = "undone" /\ o.n < r.n
              /\ \A d \in records: (d.state = "done" => d.n < o.n \/ d.n > r.n)
Tidy(p) == /\ pc[p] = "tidy"
           /\ records' = (IF Marks THEN {Happened(r): r \in {r \in records: ~Between(r)}} ELSE records)
           /\ past' = (IF Marks /\ \E r \in records: r.state = "now" THEN {[v |-> version, d |-> disk]} ELSE past)
           /\ Go(p, "clear")
           /\ UNCHANGED <<disk, raw, tmp, filling, version, told, lock, job, asked>>
(* What was taken back can't be made again once there is a newer change. *)
Superseded(r) == r.state = "undone" /\ \E d \in records: d.state = "done" /\ d.n > r.n
Clear(p) == /\ pc[p] = "clear"
            /\ LET gone == {r \in records: Superseded(r) \/ (~Late /\ job[p].kind \notin {"undo", "redo"} /\ r.state = "undone")}
               IN IF gone = {} THEN UNCHANGED records /\ Go(p, IF job[p].kind \in {"undo", "redo"} THEN "pick" ELSE "compare")
                  ELSE records' = records \ {r \in gone: \A o \in gone: o.n >= r.n} /\ UNCHANGED pc
            /\ UNCHANGED <<disk, raw, tmp, filling, past, version, told, lock, job, asked>>
(* The records are in the order of the changes. Undo takes the last one that is done, redo the one right after that. *)
Last == LET done == {r.n: r \in {r \in records: r.state = "done"}} IN IF done = {} THEN 0 ELSE CHOOSE n \in done: \A o \in done: o <= n
Following(p) == {r \in records: IF Back(p) THEN r.n = Last ELSE r.n > Last /\ \A o \in records: o.n > Last => o.n >= r.n}
Pick(p) == /\ pc[p] = "pick"
           /\ IF Following(p) = {} THEN Refuse(p) /\ UNCHANGED records
              ELSE LET r == CHOOSE r \in Following(p): TRUE
                       before == IF Back(p) THEN r.after ELSE r.before
                       after == IF Back(p) THEN r.before ELSE r.after
                   IN IF Compare /\ ~Holds(before, r.keys) THEN Refuse(p) /\ UNCHANGED records
                      ELSE /\ job' = [job EXCEPT ![p] = [@ EXCEPT !.keys = r.keys, !.before = before, !.after = after, !.record = r.n]]
                           /\ records' = (IF Marks THEN (records \ {r}) \cup {[r EXCEPT !.state = "now"]} ELSE records)
                           /\ Go(p, "write") /\ UNCHANGED lock
           /\ UNCHANGED <<disk, raw, tmp, filling, past, version, told, asked>>
(* The change failed, so its record goes, or is as it was. *)
AsBefore(p) == IF job[p].kind \in {"undo", "redo"} THEN Marked(p, IF Back(p) THEN "done" ELSE "undone") ELSE {r \in records: r.n # job[p].record}

Single(p) == Cardinality(job[p].keys) = 1
Only(p) == CHOOSE k \in job[p].keys: TRUE
Writes(p) == Single(p) /\ job[p].after[Only(p)] # None
Write(p) == /\ pc[p] = "write"
            /\ IF ~Writes(p) THEN Go(p, "change") /\ UNCHANGED <<disk, raw, tmp, past, version, records, lock, job>>
               ELSE \/ /\ IF Aside THEN tmp' = Half /\ UNCHANGED <<disk, raw, past, version>>
                                   ELSE Now([disk EXCEPT ![Only(p)] = Half]) /\ UNCHANGED <<raw, tmp>>
                       /\ Go(p, "written") /\ UNCHANGED <<records, lock, job>>
                    \/ /\ Refuse(p) /\ tmp' = None /\ records' = AsBefore(p) \* the disk is full
                       /\ UNCHANGED <<disk, raw, past, version>>
            /\ UNCHANGED <<filling, told, asked>>
Written(p) == /\ pc[p] = "written"
              /\ IF Aside THEN tmp' = job[p].after[Only(p)] /\ UNCHANGED <<disk, past, version>>
                          ELSE Now([disk EXCEPT ![Only(p)] = job[p].after[Only(p)]]) /\ UNCHANGED tmp
              /\ job' = [job EXCEPT ![p].version = version'] /\ Go(p, IF Aside THEN "change" ELSE "settle")
              /\ UNCHANGED <<raw, filling, told, records, lock, asked>>

(* The one step that counts *)
Change(p) ==
  /\ pc[p] = "change"
  /\ IF Writes(p) /\ (tmp = None \/ (job[p].before[Only(p)] = None /\ disk[Only(p)] # None))
     THEN Refuse(p) /\ records' = AsBefore(p) /\ UNCHANGED <<disk, raw, tmp, past, version>> \* RENAME_EXCL found a file, or `new` is gone
     ELSE /\ IF Writes(p) THEN Now([disk EXCEPT ![Only(p)] = tmp]) /\ tmp' = None
             ELSE IF Single(p) \/ OneStep THEN Now(Mix(job[p].after, job[p].keys)) /\ UNCHANGED tmp
             ELSE LET k == CHOOSE k \in job[p].keys: disk[k] # job[p].after[k]
                  IN Now([disk EXCEPT ![k] = job[p].after[k]]) /\ UNCHANGED tmp
          /\ raw' = (IF Writes(p) /\ ~Flush THEN raw \cup job[p].keys ELSE raw \ job[p].keys)
          /\ job' = [job EXCEPT ![p].version = version + 1] /\ UNCHANGED <<lock, records>>
          /\ Go(p, IF disk' = Mix(job[p].after, job[p].keys) \/ OneStep \/ Single(p) THEN "settle" ELSE "change")
  /\ UNCHANGED <<filling, told, asked>>
DoSettle(p) == /\ pc[p] = "settle"
               /\ past' = (IF Settle THEN {[v |-> version, d |-> disk]} ELSE past)
               /\ Go(p, "mark") /\ UNCHANGED <<disk, raw, tmp, filling, version, told, records, lock, job, asked>>
Mark(p) == /\ pc[p] = "mark"
           /\ records' = Marked(p, IF Back(p) THEN "undone" ELSE "done")
           /\ Go(p, IF RecordFirst \/ job[p].kind \in {"undo", "redo"} THEN "tell" ELSE "record")
           /\ UNCHANGED <<disk, raw, tmp, filling, past, version, told, lock, job, asked>>
Tell(p) == /\ pc[p] = "tell" /\ Refuse(p)
           /\ told' = (IF job[p].version > told THEN job[p].version ELSE told)
           /\ UNCHANGED <<disk, raw, tmp, filling, past, version, records, asked>>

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
           \/ Take(p) \/ DoCompare(p) \/ Record(p) \/ Tidy(p) \/ Clear(p) \/ Pick(p) \/ Write(p) \/ Written(p) \/ Change(p)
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
InOrder == [][\A p \in Copies: (pc[p] = "change" /\ pc'[p] # "idle" /\ disk' # disk) => (Back(p) => <<disk', disk>> \in made) /\ (job[p].kind = "redo" => <<disk, disk'>> \in made)]_vars
\* What was taken back can be made again until a newer change is made. One that failed doesn't count.
Forgotten(r) == r.state = "undone" /\ ~\E s \in records': s.n = r.n
RedoStays == [][\A r \in records: Forgotten(r) => \E d \in records: d.state = "done" /\ d.n > r.n]_vars
OnlyAsked == [][disk' # disk => Arrives \/ (\E p \in Copies: pc[p] = "change" /\ Asked(p)) \/ (PowerCut /\ Survives)]_vars
=============================================================================
