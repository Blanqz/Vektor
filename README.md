# Vektor

Vektor is a language runtime centered around adaptability and virtual threads/processes. It has:

- an Ada VM with a bytecode interpreter,
- multiple JIT compilers made in C,
- a generational garbage collector,
- an adaptive layer.

The project isn't production ready. multicore execution, the concurrent collector, and some platform support are still in progress.

Files under `src/lang/vm/runtime/machine/exec/` and the `lang-vm-machine-run_slice_*.adb` files aren't compiled by `vektor.gpr`. Changes there have no effect.

## Requirements

- GNAT 13+ and `gprbuild`
- GCC 13+

## Build

```sh
gprbuild -P vektor.gpr
```
For the optimized build, pass `-cargs:Ada -O3`:

```sh
gprbuild -P vektor.gpr -j0 -q -cargs:Ada -O3
```

## Running

```sh
./obj/vm_main *.ir
```

Useful flags:

| Flag | Effect |
|---|---|
| `--no-jit` | Interpreter only |
| `--jit-threshold 1` | Compile every function on its first call |
| `--gc-stats` | Print collection pass counts and pause times |
| `--gc-stress 1 --verify` | Collect on every safepoint and check heap invariants |

Run `./obj/vm_main --help` for the full list.

## Benchmarks
The C and Java versions use the same algorithm and print the same result as the IR version.

| Kernel | Workload |
|---|---|
| `fib` | recursive Fibonacci of 30, dominated by calls and frame setup |
| `arith_loop` | 3,000,000 iterations of `acc = (acc + i*i) % 1000000007` |
| `collatz` | collatz step counts for 1 to 30,000, integer arithmetic and branches |
| `string_build` | 4,000 appends to one string, copying the whole string each time |
| `alloc_churn` | 300,000 small string allocations, all short-lived |
| `big_live` | recursion 20,000 deep, one live string per frame, then 200,000 short-lived strings |

### Method

- Each program is run 10 times and the fastest run is reported. Times are wall-clock, from launching the process to its exit, so they include process startup.
- Java runs with `-Xss64m`. With the default thread stack, `big_live` overflows at 20,000 frames.
- C is built with `gcc -std=c11 -O2`, and Java with `javac` defaults. The VM runs in its default mode (JIT on) and in `--no-jit` mode.
- Startup is measured with a program that does nothing: `startup` in the table below.

### Wall-clock results (milliseconds, best of 10)

| Kernel | VM (default) | VM (`--no-jit`) | C (`gcc -O2`) | Java (JDK, `-Xss64m`) |
|---|---:|---:|---:|---:|
| fib | 78.4 | 173.3 | 2.2 | 38.8 |
| arith_loop | 36.0 | 129.3 | 10.6 | 45.9 |
| collatz | 46.0 | 175.6 | 5.2 | 43.4 |
| string_build | 18.2 | 18.9 | 1.3 | 53.7 |
| alloc_churn | 41.8 | 57.3 | 9.3 | 48.8 |
| big_live | 76.8 | 91.7 | 7.8 | 58.4 |
| *startup (empty program)* | *13.6* | *14.5* | *1.0* | *37.5* |

### The same results with startup removed (milliseconds, approximate)

| Kernel | VM (default) | VM (`--no-jit`) | C (`gcc -O2`) | Java |
|---|---:|---:|---:|---:|
| fib | 64.7 | 158.8 | 1.2 | 1.3 |
| arith_loop | 22.3 | 114.7 | 9.6 | 8.4 |
| collatz | 32.3 | 161.1 | 4.2 | 5.9 |
| string_build | 4.5 | 4.3 | 0.3 | 16.2 |
| alloc_churn | 28.2 | 42.8 | 8.3 | 11.3 |
| big_live | 63.2 | 77.2 | 6.8 | 20.8 |

   Treat the Java kernel-time figures as rough since JIT warm-up is a large share of their time

### Results

- Vektor is worst in cases where a program is dominated by calls (`fib`) or integer arithmetic in tight loops (`arith_loop`, `collatz`). On kernel time, `fib` takes about 65 ms on the VM against about 1 ms in C and Java.
- The JIT matters most for `fib` and `collatz`. On kernel time, default mode is about 2.5 times faster than `--no-jit` on `fib`, and about 5 times faster on `collatz`.
- `string_build` is the one kernel where the VM beats Java: about 4.5 ms of kernel time against about 16 ms. C is far ahead of both, at about 0.3 ms.
- `big_live` is the workload the collector is built for. Here the VM takes about 3 times as long as Java's kernel time (63 ms against 21 ms), and about 9 times as long as C's (7 ms).
- `startup` is the fixed cost of each runtime. The VM's startup is about 14 ms, and Java's about 38 ms.

### Collector statistics for `big_live`

Run with `--gc-stats --no-jit`:

- 138 collection passes: 124 minor, 14 major
- Pause time p50 1.01 ms, max 1.43 ms
- Time spent marking: 73.4 ms

## Status

- The interpreter, JIT, and collector build and run.
- The VM runs process workers as tasks, but parts of the runtime still use global state. The C JIT caches and the specialization profiles aren't yet safe for concurrent use.
- The concurrent and multithreaded collector isn't finished.
