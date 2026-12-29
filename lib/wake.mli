(** Wakeups for the SPSC ring.

    [send] is a local debt: the caller sets [owed] and [send] pulses until
    one attempt returns 0. It does not by itself close the race with a
    consumer that sleeps after the occupancy check.

    [may_sleep] and [arm] are the two halves of the cross-process protocol
    on a shared sleeper word. The consumer calls [may_sleep] and blocks only
    if it returns [true]; the producer calls [arm] after a successful push.
    Each half stores, issues a full fence, then loads what the other half
    stored, so either the consumer sees the item or the producer sees the
    sleeper.

    [may_sleep ~store ~nonempty] stores 1, then rechecks [nonempty]. If an
    item is there it stores 0 and returns [false]. After waking, the
    consumer stores 0 itself.

    [arm]: [Awake] means no sleeper was published (or the consumer already
    cleared the word). [Pulsed] means this caller won the CAS and the pulse
    landed. [Again] means the pulse returned an errno; the sleeper word is
    restored to 1. *)

val send : owed:bool ref -> pulse:(unit -> int) -> int

type attempt =
  | Awake
  | Pulsed
  | Again of int

val arm :
  load:(unit -> int) -> cas:(int -> int -> bool) -> pulse:(unit -> int) -> attempt

val may_sleep : store:(int -> unit) -> nonempty:(unit -> bool) -> bool
