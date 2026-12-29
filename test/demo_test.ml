(* The two demo programs as real processes: both start orders, and every
   way a peer can be missing or die. Host build only (polling path). *)

let producer = Sys.argv.(1)
let consumer = Sys.argv.(2)
let shm_name = Printf.sprintf "/qnxml_demotest_%d" (Unix.getpid ())
let shm_file = "/dev/shm" ^ shm_name

let check name b =
  Printf.printf "  %-52s %s\n%!" name (if b then "ok" else "FAIL");
  if not b then begin
    (try Unix.unlink shm_file with Unix.Unix_error _ -> ());
    exit 1
  end

let contains s sub =
  let n = String.length sub in
  let rec go i = i + n <= String.length s && (String.sub s i n = sub || go (i + 1)) in
  go 0

type proc = { pid : int; out : string }

let start ?(timeout = 10.0) exe args =
  let out = Filename.temp_file "qnxml_demo" ".log" in
  let fd = Unix.openfile out [ Unix.O_WRONLY; Unix.O_TRUNC ] 0o600 in
  let env =
    Array.append
      [| "QNXML_DEMO_SHM=" ^ shm_name;
         Printf.sprintf "QNXML_DEMO_TIMEOUT=%f" timeout |]
      (Unix.environment ())
  in
  let argv = Array.of_list (exe :: args) in
  let pid = Unix.create_process_env exe argv env Unix.stdin fd fd in
  Unix.close fd;
  { pid; out }

let read p =
  let ic = open_in_bin p.out in
  let s = really_input_string ic (in_channel_length ic) in
  close_in ic;
  s

(* Exit code and output, or None (and a kill) if it outlives [within]. *)
let finish ~within p =
  let deadline = Unix.gettimeofday () +. within in
  let rec go () =
    match Unix.waitpid [ Unix.WNOHANG ] p.pid with
    | 0, _ when Unix.gettimeofday () < deadline -> Unix.sleepf 0.005; go ()
    | 0, _ ->
        Unix.kill p.pid Sys.sigkill;
        ignore (Unix.waitpid [] p.pid);
        None
    | _, Unix.WEXITED n -> Some n
    | _ -> Some (-1)
  in
  let code = go () in
  let s = read p in
  Unix.unlink p.out;
  (code, s)

let wait_output p sub =
  let deadline = Unix.gettimeofday () +. 5.0 in
  let rec go () =
    contains (read p) sub
    || (Unix.gettimeofday () < deadline && (Unix.sleepf 0.005; go ()))
  in
  go ()

let kill p =
  Unix.kill p.pid Sys.sigkill;
  ignore (Unix.waitpid [] p.pid);
  Unix.unlink p.out

let verified (code, out) =
  code = Some 0 && contains out "FIFO order ok, checksum ok"

let failed_with why (code, out) = code = Some 1 && contains out why

let () =
  print_endline "demo:";
  let p = start producer [ "20000" ] in
  let c = start consumer [] in
  let rc = finish ~within:20.0 c and rp = finish ~within:20.0 p in
  check "producer first: stream verified" (verified rc && fst rp = Some 0);

  let c = start consumer [] in
  Unix.sleepf 0.1;
  let p = start producer [ "20000" ] in
  let rc = finish ~within:20.0 c and rp = finish ~within:20.0 p in
  check "consumer first: stream verified" (verified rc && fst rp = Some 0);

  (* More messages than slots, and fewer: stuck in push, stuck in drain. *)
  let r = finish ~within:5.0 (start ~timeout:0.5 producer [ "1000" ]) in
  check "producer without a consumer gives up (push)"
    (failed_with "no progress from the consumer" r);
  let r = finish ~within:5.0 (start ~timeout:0.5 producer [ "10" ]) in
  check "producer without a consumer gives up (drain)"
    (failed_with "no progress from the consumer" r);
  let r = finish ~within:5.0 (start ~timeout:0.5 consumer []) in
  check "consumer without a producer gives up"
    (failed_with "handshake deadline" r);

  (* Peers killed mid-stream. The 10 s default timeout is in force, so
     finishing within 5 s means the death itself was noticed. *)
  let p = start producer [ "1000000000" ] in
  let c = start consumer [] in
  check "consumer attached" (wait_output c "attached to");
  Unix.sleepf 0.05;
  kill c;
  check "producer notices a killed consumer"
    (failed_with "consumer exited" (finish ~within:5.0 p));

  let p = start producer [ "1000000000" ] in
  let c = start consumer [] in
  check "consumer attached" (wait_output c "attached to");
  Unix.sleepf 0.05;
  kill p;
  check "consumer notices a killed producer"
    (failed_with "producer exited" (finish ~within:5.0 c));

  (* Left behind by a creator that died before ftruncate. *)
  close_out (open_out_bin shm_file);
  let c = start consumer [] in
  Unix.sleepf 0.1;
  let p = start producer [ "1000" ] in
  let rc = finish ~within:20.0 c and rp = finish ~within:20.0 p in
  check "an unsized leftover object does not block the demo"
    (verified rc && fst rp = Some 0);
  (try Unix.unlink shm_file with Unix.Unix_error _ -> ());
  (try Unix.unlink (shm_file ^ "_lk") with Unix.Unix_error _ -> ());
  print_endline "all demo tests passed"
