# Profiling and debugging C on macOS

How to find slow code, memory problems, crashes and logic bugs in a C program. The examples use nnn. Start with `xcprof` for speed, and use the raw tools below when you need more.

Run the commands from the project's root. For the raw tools, start `./nnn` in one pane and run `xctrace`, `leaks` or `lldb` in another.

## Contents

- [Quick way with xcprof and xctop](#quick-way-with-xcprof-and-xctop)
- [1. Time Profiler](#1-time-profiler-where-cpu-time-goes)
- [2. Leaks and Allocations](#2-leaks-and-allocations-memory)
- [3. System Trace](#3-system-trace-waiting)
- [Crashes and logic bugs](#crashes-and-logic-bugs)
  - [Sanitizers](#sanitizers-bad-memory-access-undefined-behaviour)
  - [lldb](#lldb)
  - [After a crash](#after-a-crash)

## Quick way with xcprof and xctop

Both are scripts from the personal scripts repo. They use the Time Profiler described in section 1.

`xcprof` builds with debug symbols and call counting, runs the program in this pane and records it from a new Rex pane. Quit the program normally to get the report.

For a Makefile project, run it from the project folder.

```sh
xcprof -m ./nnn ~/Code
```

To include Nerd Font icons, as `make deploy` builds.

```sh
MAKEFLAGS=O_NERD=1 xcprof -m ./nnn ~/Code
```

For plain C files, with the program's arguments after `--`.

```sh
xcprof test.c util.c -- input.txt
```

- The trace, call counts and report are in `$TMPDIR/xcprof-<name>/`. Each run replaces the last one.
- `-m` leaves `./nnn` instrumented until the next `make -B`.
- The Makefile build keeps `-Os`, the same as `make deploy`. It is not stripped.
- Call counting adds some overhead. Trust the ranking more than the exact milliseconds.

`xctop` lists the functions of a trace you already have.

Sorted by self time.

```sh
xctop cpu.trace
```

The top 20 by total time.

```sh
xctop -t -n 20 cpu.trace
```

With a calls column.

```sh
xctop -c cpu.profraw cpu.trace
```

Read it in Neovim.

```sh
xctop cpu.trace | nvim -
```

- **self** is time in the function itself. **total** includes what it calls.
- System library functions have no call count.

## 1. Time Profiler (where CPU time goes)

```sh
xctrace record --template 'Time Profiler' --output cpu.trace --attach $(pgrep -n -x nnn)
```

Use nnn, then press `^C` in the recording pane. Open the trace.

```sh
open cpu.trace
```

Reading it, in the Call Tree at the bottom:

| Tip | How |
| --- | --- |
| Most expensive functions first | tick **Invert Call Tree** |
| Hide system libraries | tick **Hide System Libraries** |
| Expand a whole branch | Option-click the triangle |
| Flame graph | change the view from Call Tree to Flame Graph |
| Only one moment | drag across the timeline |
| Only under one function | right-click it, **Focus on subtree** |
| Find a function | filter box at the bottom |

- **Weight** includes what a function calls. **Self Weight** is the function alone.
- It only samples running code. Time spent waiting does not show (use System Trace).
- For source lines, build with `make -B CFLAGS_OPTIMIZATION='-Os -g'`.
- A trace is never overwritten. Delete it or pick a new name.

## 2. Leaks and Allocations (memory)

Quickest check, no Instruments. It reports when nnn quits.

```sh
MallocStackLogging=1 leaks --atExit -- ./nnn
```

In Instruments:

```sh
xctrace record --template 'Leaks' --output leaks.trace --attach $(pgrep -n -x nnn)
```

Use nnn, then press `^C` in the recording pane. Open the trace.

```sh
open leaks.trace
```

For **Allocations**, open Instruments, choose the template and pick the running nnn as the target.

| Tip | How |
| --- | --- |
| What grows after an action | **Mark Generation**, do the action, mark again |
| Still allocated only | **Created & Persisted** |
| Who allocated it | select a row, read the stack on the right |

## 3. System Trace (waiting)

```sh
xctrace record --template 'System Trace' --time-limit 5s --output sys.trace --attach $(pgrep -n -x nnn)
open sys.trace
```

- Shows system calls, blocked threads and page faults.
- Keep recordings to a few seconds, as they get large.
- Look at **System Calls** for counts and durations.

## Crashes and logic bugs

Instruments is not the tool here.

### Sanitizers (bad memory access, undefined behaviour)

```sh
make -B CFLAGS_OPTIMIZATION='-O1 -g -fsanitize=address,undefined' LDFLAGS='-fsanitize=address,undefined'
ASAN_OPTIONS=log_path=asan UBSAN_OPTIONS=log_path=ubsan:print_stacktrace=1 ./nnn
```

- The report goes to `asan.<pid>` or `ubsan.<pid>`, so curses does not garble it.
- When done, run plain `make -B` to get a normal `./nnn` without the sanitizers. This only affects the copy in the repo folder, not the installed one. A plain `make` won't rebuild it, as no source file changed.

### lldb

```sh
make -B CFLAGS_OPTIMIZATION='-O0 -g'
```

Start `./nnn`, then attach from a second pane.

```sh
lldb -p $(pgrep -n -x nnn)
```

| Command | Does |
| --- | --- |
| `b find_below` | break on a function |
| `b nnn.c:11910` | break on a line |
| `c` | continue |
| `n` / `s` / `finish` | step over / into / out |
| `bt` | stack trace |
| `frame variable` | local variables |
| `p f.n` | print an expression |
| `watchpoint set variable ndents` | stop when it changes |
| `detach` | leave nnn running |

### After a crash

Crash reports are in `~/Library/Logs/DiagnosticReports/`.
