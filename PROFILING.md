# Profiling and debugging C on macOS

How to find slow code, memory problems, crashes and logic bugs in a C program. The examples use nnn. Start with `xcprof` for speed, and use the raw tools below when you need more.

Run the commands from the project's root. For the raw tools, start `./nnn` in one pane and run `xctrace`, `leaks` or `lldb` in another.

## Contents

- [Quick way with xcprof and xctop](#quick-way-with-xcprof-and-xctop)
- [1. Time Profiler](#1-time-profiler-where-cpu-time-goes)
  - [Call counts](#call-counts)
- [2. Leaks and Allocations](#2-leaks-and-allocations-memory)
- [3. System Trace](#3-system-trace-waiting)
- [4. Crashes and logic bugs](#4-crashes-and-logic-bugs)
  - [Sanitizers](#sanitizers-bad-memory-access-undefined-behaviour)
  - [Debugging with lldb](#debugging-with-lldb)
  - [After a crash](#after-a-crash)

## Quick way with xcprof and xctop

Both are scripts from the personal scripts repo. They use the Time Profiler described in section 1.

`xcprof` builds with debug symbols and call counting, runs the program in this pane and records it from a new Rex pane. Quit the program normally to get the report.

`xctrace` counts calls only with its Processor Trace template, which needs an M4 or later. To get both times and counts on older Macs, `xcprof` does the extra work of taking the times from Time Profiler and the counts from an instrumented build.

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

`xctop` lists the functions of a trace you already have. Give it the folder of an `xcprof` run and it finds the trace and call counts itself. After `xcprof -m ./nnn`, these run as they are.

Sorted by self time.

```sh
xctop $TMPDIR/xcprof-nnn
```

The top 20 by total time.

```sh
xctop -t -n 20 $TMPDIR/xcprof-nnn
```

Read it in Neovim.

```sh
xctop $TMPDIR/xcprof-nnn | nvim -
```

Open the same run in Instruments, for the call tree and timeline. Section 1 has tips on reading it. This trace has times only. Keep using `xctop` for call counts, or on M4 or later record them as in [Call counts](#call-counts).

```sh
xctop -i $TMPDIR/xcprof-nnn
```

Or jump to the source from a Neovim quickfix list. The list is sorted by total time. Each entry is the line where that function spent the most time, or else the line making its slowest call.

```sh
xctop -q $TMPDIR/xcprof-nnn
```

To see who called whom, print the call tree. Functions are indented under their caller. The times come from samples, so very quick calls can be missing and the order of calls is not shown.

```sh
xctop -g text $TMPDIR/xcprof-nnn | nvim -
```

Draw the same as a flowchart with Graphviz (`brew install graphviz`). `-n` keeps only the functions with the most time, which makes the chart readable.

```sh
xctop -g dot -n 30 $TMPDIR/xcprof-nnn | dot -Tsvg -o $TMPDIR/calls.svg && open $TMPDIR/calls.svg
```

Or get the functions and who calls them as JSON, for other tools.

```sh
xctop -g json $TMPDIR/xcprof-nnn >$TMPDIR/calls.json
```

For a trace you recorded yourself, such as `cpu.trace` from section 1, name only the trace. If `cpu.profraw` sits next to it, `xctop` picks it up and adds the calls column. Without that file you get times only. The two match only if they come from the same run of nnn.

```sh
xctop cpu.trace
```

- **self** is time in the function itself. **total** includes what it calls.
- System library functions have no call count.

## 1. Time Profiler (where CPU time goes)

Build a fresh `./nnn` with source lines, then start it.

```sh
CFLAGS=-g make -B
```

- The Makefile adds its own flags to `CFLAGS`, including `-Os`, which optimizes for size. So this is the same optimization level as `make deploy`.
- `-g` adds debug info, which maps the program back to source lines. It does not change how fast the code runs.

Record from a second pane.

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
- A trace is never overwritten. Delete it or pick a new name.

### Call counts

#### M4 or later

`xctrace` can record every function call with the Processor Trace template. It needs macOS 15.4 or later. These steps are untested, as they were written on an M1 Pro.

Turn on Processor Trace in System Settings, under Privacy & Security, then Developer Tools. Start `./nnn`, then record from a second pane.

```sh
xctrace record --template 'Processor Trace' --output calls.trace --attach $(pgrep -n -x nnn)
```

Use nnn briefly, then press `^C` in the recording pane. Open the trace and look for the function call counts in the detail pane.

```sh
open calls.trace
```

- If attaching is refused, sign the binary as shown under Leaks and Allocations.

#### Before M4

Build with counting.

```sh
CFLAGS=-fprofile-instr-generate LDFLAGS=-fprofile-instr-generate make -B
```

Run it, then use nnn and quit with `q`, which writes the counts.

```sh
LLVM_PROFILE_FILE=$PWD/cpu.profraw ./nnn
```

Read the counts.

```sh
xcrun llvm-profdata merge -o cpu.profdata cpu.profraw
xcrun llvm-profdata show --all-functions cpu.profdata
```

- `$PWD` matters. nnn changes folder as you browse, so a relative path writes the counts wherever you quit, and leaves an empty file where you started.
- An empty `cpu.profraw` otherwise means nnn did not exit normally, for example its pane was closed.
- System library functions are not counted.
- `./nnn` in the repo keeps the counting until you rebuild it with `make -B`. The nnn installed by `make deploy` is not affected.

## 2. Leaks and Allocations (memory)

Build a fresh `./nnn` first.

```sh
make -B
```

Quickest check, no Instruments. It reports when nnn quits.

```sh
MallocStackLogging=1 leaks --atExit -- ./nnn
```

In Instruments, macOS only lets it read a program signed for debugging. Without that, recording fails with `Unable to acquire required task port`. Make the permission file once.

```sh
/usr/libexec/PlistBuddy -c 'Add :com.apple.security.get-task-allow bool true' /tmp/debug.plist
```

Sign `./nnn` after each build, including the one above, then start it.

```sh
codesign -s - -f --entitlements /tmp/debug.plist ./nnn
```

Record from a second pane.

```sh
xctrace record --template 'Leaks' --output leaks.trace --attach $(pgrep -n -x nnn)
```

Use nnn, then press `^C` in the recording pane. Open the trace.

```sh
open leaks.trace
```

The Leaks template records **Allocations** too. Click that row in the timeline to see it.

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

## 4. Crashes and logic bugs

Instruments is not the tool here.

### Sanitizers (bad memory access, undefined behaviour)

```sh
make -B CFLAGS_OPTIMIZATION='-O1 -g -fsanitize=address,undefined' LDFLAGS='-fsanitize=address,undefined'
ASAN_OPTIONS=log_path=$PWD/san UBSAN_OPTIONS=log_path=$PWD/san:print_stacktrace=1 ./nnn
```

- `-O1` replaces the usual `-Os`. It is light enough that the stack in a report still follows your code, and fast enough to use nnn. `-g` adds the line numbers.
- Reports go to `san.<pid>` in the repo, so curses does not garble them. `$PWD` keeps them there as nnn changes folder.
- No file means nothing was found in what you did.
- To read one, `cat san.*`. The `ERROR` or `runtime error` line says what went wrong. The first line of the stack that names `nnn.c` is where to look.
- `./nnn` in the repo keeps the sanitizers until you rebuild it with `make -B`. The nnn installed by `make deploy` is not affected. A plain `make` won't rebuild it, as no source file changed.

### Debugging with lldb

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

#### Example: what the search does when you type

With the debug build running and `lldb` attached, set a breakpoint and let nnn run.

```
b find_filter_set
c
```

In nnn, press `^K` and type `r`. It freezes at the breakpoint. Show the text it was given and how it got there.

```
p query
bt
```

`p query` prints `"r"`.

`bt` lists the calls, newest first, `find_filter_set`, `find_below`, `browse`, `main`, each with its line.

Run to the end of the function, then see how many entries matched.

```
finish
p f.nhits
```

Leave nnn running and quit `lldb`.

```
detach
quit
```

#### From Neovim

The same debugger with breakpoints and variables shown in the source. The setup is in the `nvim-config` repo and uses `nvim-dap` with Xcode's `lldb-dap`.

Build for debugging as above and start `./nnn`. Then open the source in a second pane.

```sh
nvim src/nnn.c
```

`<Leader>` is Space. macOS uses `F11` for Show Desktop, so turn that off in System Settings, under Keyboard, Keyboard Shortcuts, then Mission Control.

| Key | Does |
| --- | --- |
| `F5` | attach, then continue |
| `<Leader>db` | set or clear a breakpoint |
| `F10` / `F11` / `F12` | step over / into / out |
| `<Leader>ds` | local variables |
| `<Leader>df` | stack trace |
| `<Leader>dr` | prompt for expressions |
| `<Leader>dt` | end the session and stop nnn |

##### Example: stop at the search in Neovim

With `src/nnn.c` open, find the line where the search reads a folder.

```vim
/find_read(&f, "", &ff.fltr);
```

Press `<Leader>db` on that line, then `F5` and pick **Attach by name (newest)**, then type `nnn`. If you started another nnn after the debug build, pick **Attach to a process** instead. In nnn press `^K`. Neovim stops on the line, inside `find_below`.

Press `F11` to step into `find_read`, then `<Leader>ds` to see its variables. `dir` is `""`, the folder you started the search in. `F10` steps over one line and `F5` lets nnn run on.

To leave nnn running, quit Neovim with `:qa!` instead of using `<Leader>dt`.

### After a crash

macOS writes a report to `~/Library/Logs/DiagnosticReports/`, named `nnn-<date>.ips`. It shows where nnn died, without you having to reproduce it. List them, newest first.

```sh
ls -t ~/Library/Logs/DiagnosticReports/nnn-*.ips
```

Open the newest in Console, which formats it.

```sh
open "$(ls -t ~/Library/Logs/DiagnosticReports/nnn-*.ips | head -1)"
```

Or print only the stack of the thread that crashed, with source lines where the report has them.

```sh
sed 1d "$(ls -t ~/Library/Logs/DiagnosticReports/nnn-*.ips | head -1)" | jq -r '.threads[.faultingThread].frames[] | "\(.symbol) \(.sourceFile // "") \(.sourceLine // "")"'
```

- The first line that is nnn's own function is where to look.
- The file is JSON, so `nvim` opens it too.
- To look closer, set a breakpoint on that function in `lldb` and repeat what you did.
