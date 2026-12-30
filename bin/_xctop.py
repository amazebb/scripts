"""The report of xctop: top functions from a time-profile XML export. Args: xml self|total count table|quickfix|text|dot|json [llvm-profdata text]"""

import json
import os
import sys
import xml.etree.ElementTree as ET
from collections import Counter

path, order, count = sys.argv[1], sys.argv[2], int(sys.argv[3])
form = sys.argv[4]
quickfix = form == "quickfix"
root = ET.parse(path).getroot()

# an element is written once with an id, later ones only refer to it
ids = {e.get("id"): e for e in root.iter() if e.get("id")}


def real(e):
    return ids[e.get("ref")] if e is not None and e.get("ref") else e


def count_line(table, frame, weight):
    source = real(frame.find("source"))
    if source is not None:
        where = f'{real(source.find("path")).text}:{source.get("line")}'
        table.setdefault(frame.get("name"), Counter())[where] += weight


self_time, total_time, lines, call_lines, library = Counter(), Counter(), {}, {}, {}
stacks = Counter()
samples = 0
for row in root.iter("row"):
    weight = int(real(row.find("weight")).text)
    stack = row.find("backtrace")
    if stack is None:
        tagged = real(row.find("tagged-backtrace"))
        stack = None if tagged is None else tagged.find("backtrace")
    stack = real(stack)
    frames = [] if stack is None else [real(f) for f in stack.findall("frame")]
    if not frames:
        continue
    samples += weight
    # outermost first
    stacks[tuple(f.get("name") for f in reversed(frames))] += weight
    leaf = frames[0]
    self_time[leaf.get("name")] += weight
    for f in frames:
        binary = real(f.find("binary"))
        library[f.get("name")] = "" if binary is None else binary.get("name")
    count_line(lines, leaf, weight)
    # once per sample, so recursion is not counted twice
    for name, f in {f.get("name"): f for f in frames}.items():
        total_time[name] += weight
        count_line(call_lines, f, weight)

calls = Counter()
if len(sys.argv) > 5:
    with open(sys.argv[5]) as text:
        for line in text:
            if line.startswith("  ") and line[2] != " ":
                # a static function is written as file.c:name
                name = line.strip()[:-1].rsplit(":", 1)[-1]
            elif line.startswith("    Function count:"):
                calls[name] += int(line.split()[-1])
    # also list what ran too briefly to be sampled
    for name in +calls:
        self_time[name] += 0
        total_time[name] += 0
        library.setdefault(name, "")

if not samples:
    sys.exit("xctop: no samples in the trace")


def graph():
    """Who called whom, between the functions with the most total time"""
    keep = {name for name, _ in total_time.most_common(count or None)}
    tree, edges = {}, Counter()
    for stack, weight in stacks.items():
        path = [name for name in stack if name in keep]
        children = tree
        for name in path:
            node = children.setdefault(name, [0, {}])
            node[0] += weight
            children = node[1]
        for edge in set(zip(path, path[1:])):
            edges[edge] += weight

    def ms(time):
        return round(time / 1e6, 1)

    # a function never sampled has no place in the graph
    shown = [name for name, t in total_time.most_common() if t and name in keep]
    if form == "text":
        print(f"{samples / 1e6:.0f} ms sampled\n\n total ms  total  function, indented under its caller")
        # a stack can be deeper than Python recurses
        todo = [(name, node, 0) for name, node in sorted(tree.items(), key=lambda i: i[1][0])]
        while todo:
            name, (t, children), depth = todo.pop()
            print(f"{t / 1e6:9.0f} {t / samples:6.1%}  {'  ' * depth}{name}")
            todo += [(n, c, depth + 1) for n, c in sorted(children.items(), key=lambda i: i[1][0])]
    elif form == "dot":
        print("digraph calls {\n  node [shape=box];")
        for name in shown:
            label = f"{name}\ntotal {ms(total_time[name])} ms, self {ms(self_time[name])} ms"
            if name in calls:
                label += f"\ncalls {calls[name]}"
            print(f"  {json.dumps(name)} [label={json.dumps(label)}];")
        for (caller, callee), t in edges.most_common():
            print(f'  {json.dumps(caller)} -> {json.dumps(callee)} [label="{ms(t)} ms"];')
        print("}")
    else:
        functions = [
            {"name": name, "library": library[name], "self_ms": ms(self_time[name]), "total_ms": ms(total_time[name]),
             "calls": calls.get(name), "source": lines[name].most_common(1)[0][0] if name in lines else None}
            for name in shown
        ]
        links = [{"caller": a, "callee": b, "ms": ms(t)} for (a, b), t in edges.most_common()]
        json.dump({"sampled_ms": ms(samples), "functions": functions, "edges": links}, sys.stdout, indent=2)
        print()


if form in ("text", "dot", "json"):
    graph()
    sys.exit()

if not quickfix:
    print(f"{samples / 1e6:.0f} ms sampled, sorted by {order} time\n")
    print(f'{"self ms":>9} {"self":>6} {"total ms":>9} {"total":>6}{"      calls" if calls else ""}  function (library)')
ranked = self_time if order == "self" else total_time
if quickfix:
    # without self samples, jump to the line making the slow call
    lines = call_lines | lines
    ranked = Counter({name: ranked[name] for name in lines})
for name, _ in ranked.most_common(count or None):
    s, t = self_time[name], total_time[name]
    where = lines[name].most_common(1)[0][0] if name in lines else ""
    if quickfix:
        n = f"  calls {calls.get(name, ''):>9}" if calls else ""
        times = f"total {t / 1e6:6.0f} ms {t / samples:6.1%}  self {s / 1e6:6.0f} ms {s / samples:6.1%}"
        print(f"{where}: {times}{n}  {name:24}  {os.path.basename(where)}")
        continue
    where = where and f"  {where}"
    n = f"{calls.get(name, ''):>11}" if calls else ""
    lib = f" ({library[name]})" if library[name] else ""
    print(f"{s / 1e6:9.0f} {s / samples:6.1%} {t / 1e6:9.0f} {t / samples:6.1%}{n}  {name}{lib}{where}")
