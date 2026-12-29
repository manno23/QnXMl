let send ~owed ~pulse =
  if not !owed then 0
  else
    let rc = pulse () in
    if rc = 0 then owed := false;
    rc

type attempt =
  | Awake
  | Pulsed
  | Again of int

(* Two words, each side stores one and then loads the other:
     consumer: asleep := 1;  fence;  read ring tail
     producer: ring tail := n;  fence;  read asleep
   Release/acquire does not order a store before a later load of another
   word, so without both fences each side can read the old value: the
   consumer sleeps, the producer does not pulse, and the wakeup is lost.
   With them at least one side sees the other's store. *)
let may_sleep ~store ~nonempty =
  store 1;
  Region.fence ();
  if nonempty () then begin
    store 0;
    false
  end else true

(* EAGAIN puts the flag back so the debt is not dropped. *)
let arm ~load ~cas ~pulse =
  Region.fence ();
  if load () <> 1 then Awake
  else if not (cas 1 0) then Awake
  else
    let rc = pulse () in
    if rc = 0 then Pulsed
    else begin
      ignore (cas 0 1);
      Again rc
    end
