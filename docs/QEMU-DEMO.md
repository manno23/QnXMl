# Running the demo in an AArch64 QEMU guest

`make qemu-demo` boots QNX 8.0 under `qemu-system-aarch64` and runs the
cross-built producer and consumer four times: 100,000 and 1,000,000 messages,
with each program started first. It fails unless every run exits cleanly and
the consumer verifies message order and checksum.

```sh
source .envrc
make target
make qemu-demo
```

To test binaries from another directory:

```sh
tools/qemu-demo/run.sh /path/to/dir   # holds producer.exe and consumer.exe
```

It needs the QNX SDP (`mkifs`, a licence and the aarch64le target files) and
`qemu-system-aarch64`, so it is separate from `make host` and cannot run on
ordinary CI.

The image runs entirely from RAM. It has no disk, network or SSH, so it does
not need the `com.qnx.qnx800.target.driver.virtio.devb` package that a full
`mkqnximage` guest does.

## What a pass means

It covers the real Neutrino code paths: shared memory, pulses, and the
`MsgSendv`/`MsgReceive`/`MsgReplyv` handshake between two processes.

QEMU emulates the CPU, so the reported throughput says nothing about real-time
behaviour. Emulation can also hide memory-ordering bugs. Use the Pi 5 for both.
