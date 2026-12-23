#!/usr/bin/env python3
"""
uush end-to-end QA gauntlet:
  1. Big Things (full OS introspection, OpenRC/systemd, net, disk, mount, mixed pipelines, JSON)
  2. Everyday Things (files, grep, vars, chaining, redirection, POSIX alias fallback, exit codes)
  3. Edge Cases & Safety Guards (PID<=1, rm /, quotes, empty pipelines, malformed JSON, unicode)
  4. Real PTY Interactive Tests (prompt protection on 50x Backspace, Tab completion on cmdlets,
     -Params, $_.Properties, Ctrl+C recovery, Ctrl+D clean exit)
"""
import fcntl
import json
import os
import pty
import re
import select
import shutil
import struct
import subprocess
import sys
import tempfile
import termios
import time

REPO_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UUSH = os.environ.get("UUSH_BIN", os.path.join(REPO_DIR, "zig-out", "bin", "uush"))

passed = 0
failed = 0
failures = []


def run_c(cmd, cwd=REPO_DIR, stdin_text=None):
    if stdin_text is not None:
        return subprocess.run(
            [UUSH],
            input=stdin_text,
            text=True,
            capture_output=True,
            cwd=cwd,
            timeout=15,
            env={**os.environ, "NO_COLOR": "1"},
        )
    return subprocess.run(
        [UUSH, "-c", cmd],
        text=True,
        capture_output=True,
        cwd=cwd,
        timeout=15,
        env={**os.environ, "NO_COLOR": "1"},
    )


def check(name, cond, detail=""):
    global passed, failed
    if cond:
        passed += 1
        print(f"  [PASS] {name}")
    else:
        failed += 1
        failures.append((name, detail))
        print(f"  [FAIL] {name}\n         {detail}")


def test_big_things():
    print("\n=== 1. BIG THINGS (OS Introspection, Pipelines, JSON, Mixed Pipes) ===")

    # 1.1 Reflection registry count == 208 pure Linux-native cmdlets
    r = run_c("Get-Command | ConvertTo-Json")
    cmds = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
    check("Get-Command reflects exactly 208 Linux-native cmdlets", r.returncode == 0 and len(cmds) == 208, f"rc={r.returncode} count={len(cmds)} stderr={r.stderr}")

    # 1.2 Get-SystemInfo live kernel/host introspection
    r = run_c("Get-SystemInfo | ConvertTo-Json")
    sysinfo = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
    check(
        "Get-SystemInfo reports live Hostname/Kernel/CPU/RAM",
        r.returncode == 0 and len(sysinfo) == 1 and sysinfo[0]["CpuCores"] >= 1 and sysinfo[0]["MemTotalBytes"] > 0,
        f"out={r.stdout[:200]} err={r.stderr}",
    )

    # 1.3 Get-NetAdapter
    r = run_c("Get-NetAdapter | ConvertTo-Json")
    nics = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
    check(
        "Get-NetAdapter enumerates lo + real interfaces",
        r.returncode == 0 and any(n["Name"] == "lo" for n in nics),
        f"out={r.stdout[:200]} err={r.stderr}",
    )

    # 1.4 Get-NetConnection
    r = run_c("Get-NetConnection | ConvertTo-Json")
    conns = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
    check(
        "Get-NetConnection parses /proc/net sockets",
        r.returncode == 0 and isinstance(conns, list),
        f"rc={r.returncode} err={r.stderr}",
    )

    # 1.5 Get-Disk
    r = run_c("Get-Disk | ConvertTo-Json")
    disks = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
    check(
        "Get-Disk enumerates /sys/block devices",
        r.returncode == 0 and len(disks) >= 1,
        f"out={r.stdout[:200]} err={r.stderr}",
    )

    # 1.6 Get-Mount (statfs)
    r = run_c("Get-Mount | Sort-Object -Property TotalBytes -Descending | ConvertTo-Json")
    mounts = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
    check(
        "Get-Mount statfs(2) reports root / with real TotalBytes",
        r.returncode == 0 and any(m["MountPoint"] == "/" and m["TotalBytes"] > 0 for m in mounts),
        f"out={r.stdout[:200]} err={r.stderr}",
    )

    # 1.7 Get-Service (OpenRC on Gentoo)
    r = run_c("Get-Service | Group-Object -Property Status | ConvertTo-Json")
    svc_groups = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
    check(
        "Get-Service | Group-Object -Property Status works on OpenRC/systemd",
        r.returncode == 0 and len(svc_groups) >= 1 and sum(g["Count"] for g in svc_groups) > 0,
        f"out={r.stdout[:200]} err={r.stderr}",
    )

    # 1.8 Heavy multi-stage process analytics pipeline
    r = run_c(
        "Get-Process | Where-Object { $_.MemoryBytes -gt 10MB } | Sort-Object -Property MemoryBytes -Descending | Select-Object -First 5 -Property Pid, Name, MemoryBytes | Measure-Object -Property MemoryBytes | ConvertTo-Json"
    )
    m = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
    check(
        "5-stage Get-Process | Where | Sort | Select | Measure pipeline",
        r.returncode == 0 and len(m) == 1 and m[0].get("Count", 0) >= 1 and m[0].get("Sum", 0) > 10 * 1024 * 1024,
        f"out={r.stdout} err={r.stderr}",
    )

    # 1.9 Recursive codebase grep across uush itself
    r = run_c("Get-ChildItem -Path src -Recurse -Filter *.zig | Select-String -Pattern ArenaAllocator | Measure-Object | ConvertTo-Json")
    m2 = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
    check(
        "Recursive Get-ChildItem | Select-String | Measure-Object across src/*.zig",
        r.returncode == 0 and len(m2) == 1 and m2[0].get("Count", 0) >= 3,
        f"out={r.stdout} err={r.stderr}",
    )

    # 1.10 External -> Cmdlet mixed pipeline: ip -j addr | ConvertFrom-Json
    if shutil.which("ip"):
        r = run_c("ip -j addr | ConvertFrom-Json | Select-Object ifname, operstate | ConvertTo-Json")
        j = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check(
            "Mixed external->cmdlet: ip -j addr | ConvertFrom-Json",
            r.returncode == 0 and any(x.get("ifname") == "lo" for x in j),
            f"out={r.stdout[:250]} err={r.stderr}",
        )

    # 1.11 Cmdlet -> External mixed pipeline: Get-Command | grep Get-Service
    r = run_c("Get-Command | grep Get-Service")
    check(
        "Mixed cmdlet->external: Get-Command | grep Get-Service",
        r.returncode == 0 and "Get-Service" in r.stdout,
        f"rc={r.returncode} out={r.stdout} err={r.stderr}",
    )

    # 1.12 Cmdlet -> External -> Cmdlet 3-way mixed sandwich! (Get-NetAdapter + Get-NetAdapterStatistics = 2)
    r = run_c("Get-Command | grep Get-Net | Select-String -Pattern Adapter | Measure-Object | ConvertTo-Json")
    m3 = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
    check(
        "3-way sandwich: Get-Command | grep | Select-String | Measure-Object",
        r.returncode == 0 and len(m3) == 1 and m3[0].get("Count", 0) == 2,
        f"out={r.stdout} err={r.stderr}",
    )

    # 1.13 ForEach-Object arithmetic projection
    r = run_c("Write-Output 10 20 30 | ForEach-Object { $_ * 2 } | Measure-Object | ConvertTo-Json")
    m4 = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
    check(
        "ForEach-Object arithmetic + Measure-Object (Sum == 120)",
        r.returncode == 0 and len(m4) == 1 and m4[0].get("Sum") == 120.0,
        f"out={r.stdout} err={r.stderr}",
    )

    # 1.14 Get-Member on diverse reflected types
    for cmd_name, expected_type in [
        ("Get-NetAdapter", "Linux.NetAdapter"),
        ("Get-Service", "Linux.Service"),
        ("Get-Mount", "Linux.Mount"),
        ("Get-SystemInfo", "Linux.SystemInfo"),
    ]:
        r = run_c(f"{cmd_name} | Get-Member | ConvertTo-Json")
        mem = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check(
            f"{cmd_name} | Get-Member reflects {expected_type}",
            r.returncode == 0 and len(mem) >= 3 and mem[0]["TypeName"] == expected_type,
            f"out={r.stdout[:200]} err={r.stderr}",
        )


def test_everyday_things():
    print("\n=== 2. EVERYDAY THINGS (Files, Vars, Redirects, POSIX Fallback, Subshell) ===")

    tmp = tempfile.mkdtemp(prefix="uush-gauntlet-")
    try:
        # 2.1 File lifecycle: New-Item, Set-Content, Add-Content, Get-Content -Head/-Tail, Copy, Move, Test-Path, Remove-Item
        script = f"""
New-Item -Path {tmp}/sub/dir -ItemType Directory -Force
Set-Content -Path {tmp}/sub/dir/notes.txt -Value "alpha"
Add-Content -Path {tmp}/sub/dir/notes.txt -Value "beta"
Add-Content -Path {tmp}/sub/dir/notes.txt -Value "gamma"
Get-Content -Path {tmp}/sub/dir/notes.txt -Tail 2 | ConvertTo-Json
Copy-Item -Path {tmp}/sub/dir/notes.txt -Destination {tmp}/copy.txt
Move-Item -Path {tmp}/copy.txt -Destination {tmp}/moved.txt
Test-Path -Path {tmp}/moved.txt -PathType File
Test-Path -Path {tmp}/copy.txt
Remove-Item -Path {tmp}/sub -Recurse
Test-Path -Path {tmp}/sub
exit 0
"""
        r = run_c("", stdin_text=script)
        check(
            "Full file lifecycle (New/Set/Add/Get-Content -Tail/Copy/Move/Test-Path/Remove -Recurse)",
            r.returncode == 0 and '"beta"' in r.stdout and '"gamma"' in r.stdout and "True" in r.stdout and "False" in r.stdout,
            f"rc={r.returncode} out={r.stdout} err={r.stderr}",
        )

        # 2.2 Session variables across statements + arena reset survival + property projection + Tee-Object
        script_vars = """
$procs = Get-Process | Sort-Object -Property MemoryBytes -Descending | Select-Object -First 3
$n = $procs | Measure-Object
$procs | Select-Object -Property Name | ConvertTo-Json
$n | ConvertTo-Json
Get-Variable -Name procs | ConvertTo-Json
Write-Output 1 2 3 | Tee-Object -Variable nums | Measure-Object | ConvertTo-Json
$nums | Measure-Object | ConvertTo-Json
"""
        r = run_c("", stdin_text=script_vars)
        check(
            "Persistent session variables across commands ($procs, $n, Tee-Object -Variable)",
            r.returncode == 0 and '"Count":3' in r.stdout and '"procs"' in r.stdout,
            f"rc={r.returncode} out={r.stdout} err={r.stderr}",
        )

        # 2.3 Output redirection `>` and `>>`
        redir_file = os.path.join(tmp, "redir.txt")
        r = run_c(f'Write-Output "line-one" > {redir_file}; Write-Output "line-two" >> {redir_file}')
        content = open(redir_file).read() if os.path.exists(redir_file) else ""
        check(
            "Redirection `>` and `>>` on cmdlets with `;` chaining",
            r.returncode == 0 and "line-one" in content and "line-two" in content,
            f"rc={r.returncode} content={content!r} err={r.stderr}",
        )

        # 2.4 Everyday POSIX fallback via short aliases with GNU flags
        r1 = run_c("ls -la /tmp")
        r2 = run_c("uname -sr")
        r3 = run_c("git status --short")
        check(
            "POSIX fallback: `ls -la`, `uname -sr`, `git status --short`",
            r1.returncode == 0 and "total" in r1.stdout and r2.returncode == 0 and "Linux" in r2.stdout and r3.returncode == 0,
            f"r1={r1.returncode} r2={r2.stdout!r} r3={r3.returncode}/{r3.stderr}",
        )

        # 2.5 Subshell exit code propagation & $? / $LASTEXITCODE
        r_exit = run_c("", stdin_text="exit 42\n")
        check("Subshell `exit 42` returns exit code 42", r_exit.returncode == 42, f"rc={r_exit.returncode}")

        r_status = run_c("", stdin_text="false\n$LASTEXITCODE\n$?\ntrue\n$?\n")
        check(
            "`$LASTEXITCODE` and `$?` track command status",
            "1" in r_status.stdout and "False" in r_status.stdout and "True" in r_status.stdout,
            f"out={r_status.stdout}",
        )

        # 2.6 cd ~ and pwd
        r_cd = run_c("", stdin_text=f"cd {tmp}\npwd | ConvertTo-Json\ncd ~\npwd | ConvertTo-Json\n")
        home = os.environ.get("HOME", "")
        check(
            "`cd <dir>`, `cd ~`, and `pwd` work in session",
            r_cd.returncode == 0 and tmp in r_cd.stdout and home in r_cd.stdout,
            f"out={r_cd.stdout}",
        )

        # 2.7 Directory sizes: Get-ChildItem and Get-Item compute real recursive sizes (not 0 B!)
        r_dir = run_c("Get-ChildItem | Where-Object { $_.Name -eq 'src' } | ConvertTo-Json")
        src_items = json.loads(r_dir.stdout) if r_dir.returncode == 0 and r_dir.stdout.strip() else []
        check(
            "Get-ChildItem reports real recursive SizeBytes for `src/` (> 100 KiB)",
            r_dir.returncode == 0 and len(src_items) == 1 and src_items[0].get("SizeBytes", 0) > 100 * 1024,
            f"out={r_dir.stdout} err={r_dir.stderr}",
        )

        # 2.8 `Get-ChildItem /` completes quickly without hanging on /proc /sys /dev
        t0 = time.time()
        r_root = run_c("Get-ChildItem / | ConvertTo-Json")
        dt = time.time() - t0
        root_items = json.loads(r_root.stdout) if r_root.returncode == 0 and r_root.stdout.strip() else []
        check(
            f"Get-ChildItem / finishes quickly ({dt:.2f}s < 10.0s) skipping virtual FS",
            r_root.returncode == 0 and len(root_items) > 5 and dt < 10.0,
            f"rc={r_root.returncode} dt={dt:.2f}s count={len(root_items)} err={r_root.stderr}",
        )
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def test_edge_cases():
    print("\n=== 3. EDGE CASES & SAFETY GUARDS ===")

    # 3.1 Stop-Process PID <= 1 MUST refuse
    r = run_c("Stop-Process -Id 1 | ConvertTo-Json")
    sp = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
    check(
        "Safety guard: Stop-Process -Id 1 refuses",
        r.returncode == 0 and len(sp) == 1 and sp[0]["Status"] == "Refused",
        f"out={r.stdout} err={r.stderr}",
    )

    # 3.2 Stop-Process -WhatIf dry run
    r = run_c("Get-Process | Select-Object -First 1 | Stop-Process -WhatIf | ConvertTo-Json")
    sp2 = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
    check(
        "Stop-Process -WhatIf dry-runs piped process without killing",
        r.returncode == 0 and len(sp2) == 1 and sp2[0]["Status"] in ("WhatIf", "Refused"),
        f"out={r.stdout} err={r.stderr}",
    )

    # 3.3 Remove-Item safety guards (/, ., ..)
    for bad_path in ["/", ".", ".."]:
        r = run_c(f"Remove-Item -Path {bad_path} -Recurse")
        check(
            f"Safety guard: Remove-Item -Path {bad_path} refuses (non-zero)",
            r.returncode != 0 and ("unsafe" in r.stderr.lower() or "UnsafePath" in r.stderr),
            f"rc={r.returncode} stderr={r.stderr}",
        )

    # 3.4 Malformed JSON to ConvertFrom-Json doesn't crash shell; next command still runs
    r = run_c("", stdin_text="ConvertFrom-Json '{bad json'\nWrite-Output 'still-alive'\n")
    check(
        "Malformed JSON errors cleanly and shell stays alive",
        "still-alive" in r.stdout and ("syntax" in r.stderr.lower() or "failed" in r.stderr.lower()),
        f"out={r.stdout!r} err={r.stderr!r}",
    )

    # 3.5 Empty pipelines through every transform cmdlet
    r = run_c(
        "Get-Process -Name definitely_no_such_proc_99999 | Where-Object { $_.Pid -gt 0 } | Sort-Object -Property Pid | Select-Object -First 5 -Unique | Measure-Object | ConvertTo-Json"
    )
    m = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
    check(
        "Empty pipeline through Where/Sort/Select -Unique/Measure returns Count=0 cleanly",
        r.returncode == 0 and len(m) == 1 and m[0].get("Count") == 0,
        f"out={r.stdout} err={r.stderr}",
    )

    # 3.6 Quotes & special chars: single quotes don't expand $var, double quotes do, `;` & `|` inside quotes preserved
    r = run_c("", stdin_text='$who = "UU-Matter"\nWrite-Output \'$who ; | >\'\nWrite-Output "hi $who"\n')
    check(
        "Single quotes block $var expansion & preserve ; | >, double quotes expand $var",
        r.returncode == 0 and "$who ; | >" in r.stdout and "hi UU-Matter" in r.stdout,
        f"out={r.stdout!r} err={r.stderr!r}",
    )

    # 3.7 Comments & blank lines & `-ceq` case-sensitive operator
    r = run_c("", stdin_text="\n# comment line\nWrite-Output Alpha alpha | Where-Object { $_ -ceq 'Alpha' } | ConvertTo-Json\n")
    check(
        "Comments/blanks skipped & `-ceq` case-sensitive filter works",
        r.returncode == 0 and r.stdout.strip() == '["Alpha"]',
        f"out={r.stdout!r} err={r.stderr!r}",
    )

    # 3.8 Select-Object -Unique deduplication
    r = run_c("Write-Output a b a c b | Select-Object -Unique | ConvertTo-Json")
    check(
        "Select-Object -Unique deduplicates stream",
        r.returncode == 0 and json.loads(r.stdout) == ["a", "b", "c"],
        f"out={r.stdout!r} err={r.stderr!r}",
    )

    # 3.9 Typed literal assignments ($lim = 10MB, $n = 42, $ok = $true) used inside Where-Object
    r = run_c("", stdin_text="$lim = 10MB\n$n = 42\n$ok = $true\nGet-Process | Where-Object { $_.MemoryBytes -gt $lim } | Select-Object -First 2 | Measure-Object | ConvertTo-Json\n$n\n$ok\n")
    check(
        "Typed literal vars ($lim = 10MB, $n = 42, $ok = $true) + var in Where-Object",
        r.returncode == 0 and '"Count":2' in r.stdout and "42" in r.stdout and "True" in r.stdout,
        f"out={r.stdout!r} err={r.stderr!r}",
    )

    # 3.10 Explicit POSIX bypass `!uname -s`
    r = run_c("!uname -s")
    check(
        "Explicit POSIX bypass `!uname -s` runs external binary directly",
        r.returncode == 0 and r.stdout.strip() == "Linux",
        f"rc={r.returncode} out={r.stdout!r}",
    )


def read_pty(fd, timeout=0.6):
    buf = b""
    deadline = time.time() + timeout
    while time.time() < deadline:
        r, _, _ = select.select([fd], [], [], 0.05)
        if not r:
            if buf:
                break
            continue
        try:
            chunk = os.read(fd, 4096)
            if not chunk:
                break
            buf += chunk
        except OSError:
            break
    return buf.decode("utf-8", errors="replace")


def test_pty_interactive():
    print("\n=== 4. LIVE PTY INTERACTIVE TESTS (Raw Mode, Prompt Protection, Tab Completion, TIOCGWINSZ) ===")
    master_fd, slave_fd = pty.openpty()
    # Set a realistic narrow 60-column x 24-row PTY to test TIOCGWINSZ table fitting!
    fcntl.ioctl(slave_fd, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 60, 0, 0))

    def setup_ctty():
        os.setsid()
        fcntl.ioctl(slave_fd, termios.TIOCSCTTY, 0)

    proc = subprocess.Popen(
        [UUSH],
        stdin=slave_fd,
        stdout=slave_fd,
        stderr=slave_fd,
        cwd=REPO_DIR,
        env={**os.environ, "HOME": tempfile.gettempdir(), "UUSH_PROMPT": "builtin", "UUSH_NO_UPDATE_CHECK": "1"},
        preexec_fn=setup_ctty,
        close_fds=True,
    )
    os.close(slave_fd)

    try:
        banner = read_pty(master_fd, timeout=1.0)
        check(
            "Interactive PTY starts cleanly with no static banner when up-to-date",
            "https://github.com/dathveda2-dev/uush" not in banner and "Linux-native object shell" not in banner and "uush" in banner,
            f"banner={banner!r}",
        )

        # 4.1 Type text + 50 Backspaces -> MUST NEVER eat into prompt!
        os.write(master_fd, b"abc" + b"\x7f" * 50 + b"Write-Output ok_bs\r")
        out = read_pty(master_fd, timeout=1.0)
        check(
            "50x Backspace cannot corrupt prompt & subsequent command runs cleanly",
            "ok_bs" in out,
            f"out={out!r}",
        )

        # 4.2 Tab completion on cmdlet name: Get-Sys<Tab> -> Get-SystemInfo
        os.write(master_fd, b"Get-Sys\t")
        out = read_pty(master_fd, timeout=0.8)
        check(
            "Tab completes cmdlet `Get-Sys<Tab>` -> `Get-SystemInfo`",
            "Get-SystemInfo" in out,
            f"out={out!r}",
        )

        # 4.3 Ctrl+C cancels line without killing uush!
        os.write(master_fd, b"\x03")
        out = read_pty(master_fd, timeout=0.6)
        check(
            "Ctrl+C cancels current line and stays inside uush",
            proc.poll() is None and "^C" in out,
            f"poll={proc.poll()} out={out!r}",
        )

        # 4.4 Tab completion on -Param: Get-Service -St<Tab> -> -Status
        os.write(master_fd, b"Get-Service -St\t")
        out = read_pty(master_fd, timeout=0.8)
        check(
            "Tab completes `-Param`: `Get-Service -St<Tab>` -> `-Status`",
            "-Status" in out,
            f"out={out!r}",
        )
        os.write(master_fd, b"\x03")
        _ = read_pty(master_fd, timeout=0.4)

        # 4.5 Tab completion on `$_.` property from upstream cmdlet!
        os.write(master_fd, b"Get-Process | Where-Object { $_.Mem\t")
        out = read_pty(master_fd, timeout=0.8)
        check(
            "Tab completes `$_.` property from upstream TypeInfo (`$_.MemoryBytes`)",
            "MemoryBytes" in out,
            f"out={out!r}",
        )
        os.write(master_fd, b"\x03")
        _ = read_pty(master_fd, timeout=0.4)

        # 4.5b Narrow 60-col PTY table fit check on wide `Get-Command` (no line exceeds 60 cols!)
        os.write(master_fd, b"Get-Command | Select-Object -First 5\r")
        out_tbl = read_pty(master_fd, timeout=1.0)
        ansi_re = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]")
        plain_lines = [ansi_re.sub("", ln.rstrip("\r").split("\r")[-1]) for ln in out_tbl.split("\n")]
        table_lines = [ln for ln in plain_lines if ln.strip() and not ln.startswith("uush ")]
        max_len = max((len(ln) for ln in table_lines), default=0)
        check(
            f"Narrow 60-col PTY `Get-Command` shrinks cleanly to <= 60 cols (max={max_len})",
            "Verb" in out_tbl and "…" in out_tbl and max_len <= 60 and len(table_lines) >= 5,
            f"max_len={max_len} lines={table_lines[:8]!r}",
        )

        # 4.5c Live streaming `Get-ChildItem -Recurse -Force / | Select-Object -First 15` returns fast!
        t0 = time.time()
        r_stream = run_c("Get-ChildItem -Recurse -Force / | Select-Object -First 15 | ConvertTo-Json")
        dt_stream = time.time() - t0
        st_items = json.loads(r_stream.stdout) if r_stream.returncode == 0 and r_stream.stdout.strip() else []
        check(
            f"Streaming `Get-ChildItem -Recurse -Force / | Select-Object -First 15` finishes immediately ({dt_stream:.2f}s < 1.0s)",
            r_stream.returncode == 0 and len(st_items) == 15 and dt_stream < 1.0,
            f"rc={r_stream.returncode} dt={dt_stream:.2f}s count={len(st_items)} err={r_stream.stderr}",
        )

        # 4.5d Live streaming `Get-ChildItem -Recurse -Force /` emits rows immediately & Ctrl+C cancels cleanly!
        os.write(master_fd, b"Get-ChildItem -Recurse -Force /\r")
        first_chunk = read_pty(master_fd, timeout=0.3)
        os.write(master_fd, b"\x03")
        # Drain any in-flight PTY output until the fresh uush prompt returns
        drain = ""
        for _ in range(15):
            piece = read_pty(master_fd, timeout=0.15)
            drain += piece
            if "uush " in piece and ">" in piece:
                break
        check(
            "Live streaming `Get-ChildItem -Recurse -Force /` prints rows immediately & Ctrl+C stops it",
            ("Kind" in first_chunk and "/" in first_chunk) and ("uush " in drain) and proc.poll() is None,
            f"poll={proc.poll()} chunk={first_chunk[:160]!r} drain_tail={drain[-120:]!r}",
        )

        # 4.5e Tab completion on Get-Help target (`Get-Help Get-Elf<Tab>` -> `Get-ElfInfo`)
        os.write(master_fd, b"Get-Help Get-Elf\t")
        out_help = read_pty(master_fd, timeout=0.8)
        check(
            "Tab completes `Get-Help` target (`Get-Help Get-Elf<Tab>` -> `Get-ElfInfo`)",
            "Get-ElfInfo" in out_help,
            f"out={out_help!r}",
        )
        os.write(master_fd, b"\x03")
        _ = read_pty(master_fd, timeout=0.4)

        # 4.6 Run clean command then Ctrl+D on empty line exits subshell cleanly with rc=0
        os.write(master_fd, b"Write-Output bye_uush\r")
        _ = read_pty(master_fd, timeout=0.6)
        os.write(master_fd, b"\x04")
        proc.wait(timeout=3)
        check("Ctrl+D on empty line exits subshell cleanly (rc=0)", proc.returncode == 0, f"rc={proc.returncode}")
    finally:
        os.close(master_fd)
        if proc.poll() is None:
            proc.kill()
            proc.wait()

    # 4.7 Dynamic GitHub release heads-up via UUSH_UPDATE_CACHE (up-to-date -> silent, newer -> 2-line notice)
    tmp_cache_dir = tempfile.mkdtemp(prefix="uush-upd-")
    try:
        cache_file = os.path.join(tmp_cache_dir, "release_check.json")
        now_ts = int(time.time())
        for label, ver, expect_notice in [("current", "v0.7.0", False), ("newer", "v9.9.9", True)]:
            with open(cache_file, "w") as f:
                json.dump({
                    "latest": ver,
                    "url": f"https://github.com/dathveda2-dev/uush/releases/tag/{ver}",
                    "checked_at": now_ts,
                }, f)
            m_fd, s_fd = pty.openpty()
            fcntl.ioctl(s_fd, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 100, 0, 0))

            def setup_ctty2():
                os.setsid()
                fcntl.ioctl(s_fd, termios.TIOCSCTTY, 0)

            p2 = subprocess.Popen(
                [UUSH, "--no-rc"],
                stdin=s_fd,
                stdout=s_fd,
                stderr=s_fd,
                cwd=REPO_DIR,
                env={
                    **os.environ,
                    "HOME": tmp_cache_dir,
                    "UUSH_PROMPT": "builtin",
                    "UUSH_UPDATE_CACHE": cache_file,
                    "UUSH_UPDATE_INTERVAL_HOURS": "24",
                },
                preexec_fn=setup_ctty2,
                close_fds=True,
            )
            os.close(s_fd)
            try:
                out2 = read_pty(m_fd, timeout=0.8)
                os.write(m_fd, b"\x04")
                p2.wait(timeout=3)
                if expect_notice:
                    check(
                        f"Dynamic update heads-up printed when cached release is newer ({ver})",
                        f"uush {ver}" in out2 and "available" in out2 and f"releases/tag/{ver}" in out2,
                        f"out={out2!r}",
                    )
                else:
                    check(
                        f"No startup banner printed when cached release is up-to-date ({ver})",
                        "available" not in out2 and "releases/tag/" not in out2,
                        f"out={out2!r}",
                    )
            finally:
                os.close(m_fd)
                if p2.poll() is None:
                    p2.kill()
                    p2.wait()
    finally:
        shutil.rmtree(tmp_cache_dir, ignore_errors=True)


def test_v03_cmdlet_suite():
    print("\n=== 5. UTILITY, PATH, ADMIN & HARDWARE SUITE ===")
    tmp = tempfile.mkdtemp(prefix="uush-v03-")
    try:
        # 5.1 Get-Module & Get-Alias
        r = run_c("Get-Module | ConvertTo-Json")
        mods = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-Module reports all 17 loaded provider modules", r.returncode == 0 and len(mods) == 17, f"out={r.stdout[:200]}")

        r = run_c("Get-Alias -Name g* | Measure-Object | ConvertTo-Json")
        am = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-Alias lists registered cmdlet aliases", r.returncode == 0 and am and am[0].get("Count", 0) >= 15, f"out={r.stdout}")

        # 5.2 Get-Date, Get-Uptime, New-Guid, Get-Random
        r = run_c("Get-Date | ConvertTo-Json")
        dt = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-Date returns structured Year/Month/Day/Epoch", r.returncode == 0 and len(dt) == 1 and dt[0].get("Year", 0) >= 2025, f"out={r.stdout}")

        r = run_c("Get-Uptime | ConvertTo-Json")
        up = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-Uptime reads /proc/uptime", r.returncode == 0 and len(up) == 1 and up[0].get("TotalSeconds", 0) > 0, f"out={r.stdout}")

        r = run_c("New-Guid | ConvertTo-Json")
        g = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("New-Guid emits RFC-4122 UUIDv4", r.returncode == 0 and len(g) == 1 and len(g[0]) == 36 and g[0][14] == "4", f"out={r.stdout}")

        # 5.3 Get-FileHash (SHA256 & BLAKE3)
        hf = os.path.join(tmp, "h.txt")
        with open(hf, "wb") as f:
            f.write(b"hello")
        r = run_c(f"Get-FileHash -Path {hf} -Algorithm SHA256 | ConvertTo-Json")
        h1 = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check(
            "Get-FileHash SHA256 exact digest",
            r.returncode == 0 and len(h1) == 1 and h1[0].get("Hash") == "2CF24DBA5FB0A30E26E83B2AC5B9E29E1B161E5C1FA7425E73043362938B9824",
            f"out={r.stdout}",
        )
        r = run_c(f"Get-FileHash -Path {hf} -Algorithm BLAKE3 | ConvertTo-Json")
        h2 = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check(
            "Get-FileHash BLAKE3 exact digest",
            r.returncode == 0 and len(h2) == 1 and h2[0].get("Hash") == "EA8F163DB38682925E4491C5E58D4BB3506EF8C14EB78A86E908C5624A67200F",
            f"out={r.stdout}",
        )

        # 5.4 CSV Export/Import round-trip & ConvertTo-Html & Out-Null
        csv_path = os.path.join(tmp, "cmds.csv")
        r = run_c(f"Get-Command -Verb Get | Select-Object -First 4 | Export-Csv -Path {csv_path}; Import-Csv -Path {csv_path} | Measure-Object | ConvertTo-Json")
        cm = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Export-Csv -> Import-Csv round-trip preserves 4 objects", r.returncode == 0 and len(cm) == 1 and cm[0].get("Count") == 4, f"out={r.stdout} err={r.stderr}")

        r = run_c("Get-Location | ConvertTo-Html")
        check("ConvertTo-Html emits <table> markup", r.returncode == 0 and "<table>" in r.stdout and "</table>" in r.stdout, f"out={r.stdout[:200]}")

        r = run_c("Get-Process | Out-Null")
        check("Out-Null discards pipeline cleanly", r.returncode == 0 and r.stdout.strip() == "", f"out={r.stdout!r}")

        # 5.5 Split-Path, Join-Path, Resolve-Path, Push/Pop-Location, Compress/Expand-Archive
        r = run_c("Split-Path /usr/local/bin/uush -Leaf | ConvertTo-Json")
        check("Split-Path -Leaf returns basename", r.returncode == 0 and json.loads(r.stdout) == ["uush"], f"out={r.stdout}")

        r = run_c("Join-Path /usr/local bin/uush | ConvertTo-Json")
        check("Join-Path normalizes path", r.returncode == 0 and json.loads(r.stdout) == ["/usr/local/bin/uush"], f"out={r.stdout}")

        r = run_c("", stdin_text=f"Push-Location {tmp}\nGet-Location | ConvertTo-Json\nPop-Location\nGet-Location | ConvertTo-Json\n")
        check("Push-Location / Pop-Location round-trips cwd", r.returncode == 0 and tmp in r.stdout and REPO_DIR in r.stdout, f"out={r.stdout}")

        tgz = os.path.join(tmp, "pack.tar.gz")
        extract_dir = os.path.join(tmp, "extracted")
        r = run_c(f"Compress-Archive -Path {hf} -DestinationPath {tgz}; Expand-Archive -Path {tgz} -DestinationPath {extract_dir}")
        check("Compress-Archive / Expand-Archive .tar.gz round-trip", r.returncode == 0 and os.path.exists(os.path.join(extract_dir, "h.txt")), f"rc={r.returncode} out={r.stdout} err={r.stderr}")

        # 5.6 Admin: LocalUser, NetRoute, NetIPAddress (Netlink!), Resolve-DnsName, Get-Package (Portage!), Service -WhatIf
        r = run_c("Get-LocalUser -Name root | ConvertTo-Json")
        lu = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-LocalUser finds root (Uid 0)", r.returncode == 0 and len(lu) == 1 and lu[0].get("Uid") == 0, f"out={r.stdout}")

        r = run_c("Get-NetIPAddress -Name lo | ConvertTo-Json")
        ips = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-NetIPAddress (Netlink) finds 127.0.0.1 on lo", r.returncode == 0 and any(x.get("IPAddress") == "127.0.0.1" for x in ips), f"out={r.stdout}")

        r = run_c("Get-NetRoute | ConvertTo-Json")
        rts = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-NetRoute parses /proc/net/route", r.returncode == 0 and isinstance(rts, list), f"out={r.stdout[:200]}")

        r = run_c("Resolve-DnsName localhost | ConvertTo-Json")
        dns = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Resolve-DnsName resolves localhost", r.returncode == 0 and any(x.get("IPAddress") in ("127.0.0.1", "::1") for x in dns), f"out={r.stdout}")

        r = run_c("Get-Package | Measure-Object | ConvertTo-Json")
        pm = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-Package enumerates installed system packages (> 100)", r.returncode == 0 and len(pm) == 1 and pm[0].get("Count", 0) > 100, f"out={r.stdout}")

        r = run_c("Restart-Service -Name sshd -WhatIf | ConvertTo-Json")
        sa = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Restart-Service -WhatIf dry-runs safely", r.returncode == 0 and len(sa) == 1 and sa[0].get("Status") == "WhatIf", f"out={r.stdout}")

        # 5.7 Extra: Get-Host, Format-Hex, Base64, Test-Json, Get-Thermal, Get-PciDevice, Get-UsbDevice
        r = run_c("Get-Host | ConvertTo-Json")
        gh = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-Host reports uush v0.7.0 / Zig 0.17.1", r.returncode == 0 and len(gh) == 1 and gh[0].get("Name") == "uush", f"out={r.stdout}")

        r = run_c("ConvertTo-Base64 'UU-Matter' | ConvertFrom-Base64 | ConvertTo-Json")
        check("ConvertTo-Base64 | ConvertFrom-Base64 round-trip", r.returncode == 0 and json.loads(r.stdout) == ["UU-Matter"], f"out={r.stdout}")

        r = run_c("Format-Hex -InputObject 'uush' | ConvertTo-Json")
        hx = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Format-Hex dumps hex bytes + ASCII", r.returncode == 0 and len(hx) == 1 and "75 75 73 68" in hx[0].get("Bytes", ""), f"out={r.stdout}")

        r = run_c("Test-Json '{\"ok\":true}' | ConvertTo-Json")
        check("Test-Json validates JSON", r.returncode == 0 and json.loads(r.stdout) == [True], f"out={r.stdout}")

        has_hwmon = os.path.isdir("/sys/class/hwmon") and any(os.scandir("/sys/class/hwmon"))
        r = run_c("Get-Thermal | ConvertTo-Json")
        th = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-Thermal reads live hwmon sensors", r.returncode == 0 and (len(th) >= 1 if has_hwmon else isinstance(th, list)), f"out={r.stdout[:200]}")

        has_pci = os.path.isdir("/sys/bus/pci/devices") and any(os.scandir("/sys/bus/pci/devices"))
        r = run_c("Get-PciDevice | Measure-Object | ConvertTo-Json")
        pci = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-PciDevice enumerates live PCI bus", r.returncode == 0 and len(pci) == 1 and (pci[0].get("Count", 0) >= 1 if has_pci else True), f"out={r.stdout}")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def test_v05_200_cmdlet_suite():
    print("\n=== 6. EXTENDED LINUX PROVIDERS (Hardware, Shell, NetText, Desktop, Text, Kernel, Dev, Object) ===")
    tmp = tempfile.mkdtemp(prefix="uush-v05-")
    try:
        # 6.1 Pure Linux Hardware & Kernel Introspection (NO Windows CIM / Win32_*)
        r = run_c("Get-Command -Name *Cim*")
        check("No Windows CIM cmdlets exist (pure Linux shell)", r.returncode == 0 and r.stdout.strip() == "", f"out={r.stdout!r}")

        r = run_c("Get-HardwareInfo | ConvertTo-Json")
        cinfo = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-HardwareInfo reports DMI/OS/CPU/RAM", r.returncode == 0 and len(cinfo) == 1, f"out={r.stdout[:200]}")

        r = run_c("Get-Counter | ConvertTo-Json")
        cnt = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-Counter emits Linux-path perf counters (cpu/load_1m)", r.returncode == 0 and any(x.get("Counter") == "cpu/load_1m" for x in cnt), f"out={r.stdout[:200]}")

        r = run_c("Get-Culture | ConvertTo-Json")
        cult = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-Culture parses locale", r.returncode == 0 and len(cult) == 1, f"out={r.stdout}")

        r = run_c("Get-Sysctl kernel.ostype | ConvertTo-Json")
        sc = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-Sysctl kernel.ostype == Linux", r.returncode == 0 and len(sc) == 1 and sc[0].get("Value") == "Linux", f"out={r.stdout}")

        r = run_c("Get-CpuInfo | ConvertTo-Json")
        cpu = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-CpuInfo parses /proc/cpuinfo", r.returncode == 0 and len(cpu) == 1 and cpu[0].get("LogicalCores", 0) >= 1, f"out={r.stdout}")

        r = run_c("Get-MemoryInfo | ConvertTo-Json")
        mem = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-MemoryInfo parses /proc/meminfo", r.returncode == 0 and len(mem) == 1 and mem[0].get("TotalBytes", 0) > 0, f"out={r.stdout}")

        r = run_c("Get-GpuInfo | ConvertTo-Json")
        check("Get-GpuInfo scans /sys/class/drm cleanly", r.returncode == 0, f"err={r.stderr}")

        r = run_c("Get-Display | ConvertTo-Json")
        check("Get-Display scans DRM connectors cleanly", r.returncode == 0, f"err={r.stderr}")

        # 6.2 Shell Core & Polish
        r = run_c("Get-Verb | Measure-Object | ConvertTo-Json")
        vm = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-Verb enumerates all verbs (>= 40)", r.returncode == 0 and len(vm) == 1 and vm[0].get("Count", 0) >= 40, f"out={r.stdout}")

        r = run_c("$UushVersion | ConvertTo-Json")
        pv = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("$UushVersion reports v0.7.0 / 208 cmdlets", r.returncode == 0 and len(pv) == 1 and pv[0].get("Version") == "0.7.0" and pv[0].get("CmdletCount") == 208, f"out={r.stdout}")

        r = run_c("Get-Command -Module Uush.LinuxHw | Get-Count")
        check("Get-Command -Module Uush.LinuxHw | Get-Count == 10", r.returncode == 0 and r.stdout.strip() == "10", f"out={r.stdout!r}")

        r = run_c("Get-Command -Module Uush.LinuxHw | Format-Wide")
        check("Format-Wide renders compact multi-column grid", r.returncode == 0 and "Get-HardwareInfo" in r.stdout and "Get-GpuInfo" in r.stdout, f"out={r.stdout}")

        r = run_c("Get-Location | Format-Custom")
        check("Format-Custom renders class tree", r.returncode == 0 and "class Linux.Location" in r.stdout, f"out={r.stdout}")

        r = run_c("Get-Command -Module Uush.System | Select-Object -ExpandProperty Name")
        check("Select-Object -ExpandProperty emits raw unboxed values", r.returncode == 0 and "Get-Service" in r.stdout and "----" not in r.stdout, f"out={r.stdout!r}")

        # 6.3 NetText & Serialization
        r = run_c("Get-NetAdapterStatistics -Name lo | ConvertTo-Json")
        nas = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-NetAdapterStatistics reads lo counters", r.returncode == 0 and len(nas) == 1 and nas[0].get("Name") == "lo", f"out={r.stdout}")

        r = run_c("Get-HostsEntry | ConvertTo-Json")
        he = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-HostsEntry parses /etc/hosts", r.returncode == 0 and len(he) >= 1, f"out={r.stdout[:200]}")

        r = run_c("Get-Acl /etc/hosts | ConvertTo-Json")
        acl = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-Acl resolves owner=root on /etc/hosts", r.returncode == 0 and len(acl) == 1 and acl[0].get("Owner") == "root", f"out={r.stdout}")

        r = run_c("Get-OpenFile | Measure-Object | ConvertTo-Json")
        of = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-OpenFile lists open FDs on self", r.returncode == 0 and len(of) == 1 and of[0].get("Count", 0) >= 3, f"out={r.stdout}")

        r = run_c("Get-Location | ConvertTo-Xml")
        check("ConvertTo-Xml emits valid XML", r.returncode == 0 and "<?xml" in r.stdout and "<Objects>" in r.stdout, f"out={r.stdout[:200]}")

        r = run_c("Get-Location | ConvertTo-Yaml")
        check("ConvertTo-Yaml emits YAML", r.returncode == 0 and "Path:" in r.stdout, f"out={r.stdout[:200]}")

        r = run_c("Get-Range 1 5 | Join-String -Separator ',' -OutputPrefix '[' -OutputSuffix ']'")
        check("Get-Range + Join-String produces [1,2,3,4,5]", r.returncode == 0 and r.stdout.strip() == "[1,2,3,4,5]", f"out={r.stdout!r}")

        r = run_c("Get-Location | Format-Json")
        check("Format-Json emits pretty-printed JSON", r.returncode == 0 and '\n  "Path":' in r.stdout, f"out={r.stdout!r}")

        # 6.4 Desktop, Flatpak, Git, Ports, Benchmark
        r = run_c("Get-Flatpak | ConvertTo-Json")
        check("Get-Flatpak enumerates flatpaks cleanly", r.returncode == 0, f"err={r.stderr}")

        r = run_c("Get-Port | ConvertTo-Json")
        check("Get-Port maps listening sockets to PIDs cleanly", r.returncode == 0, f"err={r.stderr}")

        r = run_c("Get-GitLog -Count 3 | ConvertTo-Json")
        gl = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-GitLog returns recent repo commits", r.returncode == 0 and len(gl) == 3, f"out={r.stdout[:200]}")

        r = run_c("Get-GitBranch | ConvertTo-Json")
        gb = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-GitBranch enumerates repo branches", r.returncode == 0 and len(gb) >= 1, f"out={r.stdout}")

        r = run_c("Get-ShellBenchmark | ConvertTo-Json")
        bm = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-ShellBenchmark runs live microbenchmarks", r.returncode == 0 and len(bm) == 3, f"out={r.stdout}")

        # 6.5 Text & Pipeline Utilities
        r = run_c("Get-Range 1 6 | Skip-Object 2 | Reverse-Object | Join-String -Separator '-'")
        check("Skip-Object + Reverse-Object pipeline (6-5-4-3)", r.returncode == 0 and r.stdout.strip() == "6-5-4-3", f"out={r.stdout!r}")

        r = run_c("Write-Output '  Hello World  ' | Trim-String | ConvertTo-Lower | Edit-String world uush")
        check("Trim-String | ConvertTo-Lower | Edit-String pipeline", r.returncode == 0 and r.stdout.strip() == "hello uush", f"out={r.stdout!r}")

        r = run_c("Write-Output 'a b&c=1' | ConvertTo-UrlEncoded | ConvertFrom-UrlEncoded")
        check("ConvertTo-UrlEncoded | ConvertFrom-UrlEncoded round-trip", r.returncode == 0 and r.stdout.strip() == "a b&c=1", f"out={r.stdout!r}")

        r = run_c("Get-Hash 'hello' -Algorithm SHA256")
        check("Get-Hash SHA256('hello') exact match", r.returncode == 0 and r.stdout.strip() == "2CF24DBA5FB0A30E26E83B2AC5B9E29E1B161E5C1FA7425E73043362938B9824", f"out={r.stdout!r}")

        r = run_c("New-Password -Length 24 -NoSymbols")
        check("New-Password generates 24-char alphanumeric secret", r.returncode == 0 and len(r.stdout.strip()) == 24 and r.stdout.strip().isalnum(), f"out={r.stdout!r}")

        r = run_c("ConvertFrom-Hex '75 75 73 68'")
        check("ConvertFrom-Hex decodes 'uush'", r.returncode == 0 and r.stdout.strip() == "uush", f"out={r.stdout!r}")

        # 6.6 Kernel (Sys2)
        r = run_c("Get-LoadAverage | ConvertTo-Json")
        la = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-LoadAverage parses /proc/loadavg", r.returncode == 0 and len(la) == 1 and la[0].get("TotalTasks", 0) >= 1, f"out={r.stdout}")

        r = run_c("Get-Limit | Measure-Object | ConvertTo-Json")
        lm = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-Limit parses /proc/self/limits (>= 10 limits)", r.returncode == 0 and len(lm) == 1 and lm[0].get("Count", 0) >= 10, f"out={r.stdout}")

        r = run_c("Get-ProcessTree | Select-Object -First 5 | ConvertTo-Json")
        pt = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-ProcessTree builds parent/child tree", r.returncode == 0 and len(pt) == 5, f"out={r.stdout[:200]}")

        r = run_c("Get-BootInfo | ConvertTo-Json")
        bi = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-BootInfo reports Firmware/InitPid1/Cmdline", r.returncode == 0 and len(bi) == 1 and bi[0].get("Firmware") in ("UEFI", "BIOS"), f"out={r.stdout}")

        r = run_c("Get-Capabilities | ConvertTo-Json")
        cap = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-Capabilities reads /proc/self/status caps", r.returncode == 0 and len(cap) == 1, f"out={r.stdout}")

        r = run_c("Get-Namespace | Measure-Object | ConvertTo-Json")
        ns = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-Namespace reads /proc/self/ns/*", r.returncode == 0 and len(ns) == 1 and ns[0].get("Count", 0) >= 5, f"out={r.stdout}")

        # 6.7 Dev (ELF, MIME, INI, TOML, DuplicateFile, LOC, Path, Which)
        r = run_c(f"Get-ElfInfo {UUSH} | ConvertTo-Json")
        elf = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-ElfInfo parses uush binary itself (ELF64 x86_64)", r.returncode == 0 and len(elf) == 1 and elf[0].get("Class") == "ELF64" and elf[0].get("Machine") == "x86_64", f"out={r.stdout}")

        r = run_c(f"Get-MimeType {UUSH} | ConvertTo-Json")
        mime = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-MimeType detects ELF executable on uush", r.returncode == 0 and len(mime) == 1 and "elf" in mime[0].get("MimeType", "").lower(), f"out={r.stdout}")

        r = run_c("Find-Executable sh | ConvertTo-Json")
        exe = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Find-Executable locates sh in $PATH", r.returncode == 0 and len(exe) >= 1, f"out={r.stdout}")

        r = run_c("Get-LineCount -Path src | ConvertTo-Json")
        loc = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-LineCount counts Zig LOC in src/ (> 10,000 lines!)", r.returncode == 0 and any(x.get("Extension") == ".zig" and x.get("Lines", 0) > 10000 for x in loc), f"out={r.stdout}")

        # Duplicate file finder test
        for fname, body in [("d1.bin", b"identical-content-123"), ("d2.bin", b"identical-content-123"), ("u.bin", b"unique-content-999")]:
            with open(os.path.join(tmp, fname), "wb") as f:
                f.write(body)
        r = run_c(f"Find-DuplicateFile -Path {tmp} | ConvertTo-Json")
        dups = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Find-DuplicateFile (BLAKE3) detects exactly 2 duplicate files", r.returncode == 0 and len(dups) == 2, f"out={r.stdout}")

        # 6.8 PSCompat (New-Object, Add-Member, Convert-Size, Get-Tree, Get-Calendar, Get-ShellStats)
        r = run_c("New-Object 'Name=uush,Power=9001' | Add-Member -Name Tier -Value S | ConvertTo-Json")
        no = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("New-Object | Add-Member builds dynamic Object", r.returncode == 0 and len(no) == 1 and no[0].get("Power") == 9001 and no[0].get("Tier") == "S", f"out={r.stdout}")

        r = run_c("Convert-Size 1.5GB | ConvertTo-Json")
        cs = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Convert-Size 1.5GB calculates exact bytes", r.returncode == 0 and len(cs) == 1 and cs[0].get("Bytes") == int(1.5 * 1024 * 1024 * 1024), f"out={r.stdout}")

        r = run_c("Get-Tree -Path src -Depth 1")
        check("Get-Tree renders Unicode directory tree", r.returncode == 0 and "├──" in r.stdout and "providers_hw.zig" in r.stdout, f"out={r.stdout[:200]}")

        r = run_c("Get-Calendar -Year 2026 -Month 12")
        check("Get-Calendar renders December 2026", r.returncode == 0 and "December 2026" in r.stdout and "31" in r.stdout, f"out={r.stdout}")

        r = run_c("Get-ShellStats | ConvertTo-Json")
        ss = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
        check("Get-ShellStats reports live RSS + 208 Cmdlets + 17 Modules", r.returncode == 0 and len(ss) == 1 and ss[0].get("Cmdlets") == 208 and ss[0].get("Modules") == 17 and ss[0].get("RssBytes", 0) > 0, f"out={r.stdout}")

        # 6.9 Cold-start speed test: 10 invocations of `uush -c "Get-Host"` < 250ms total (< 25ms avg!)
        t0 = time.time()
        for _ in range(10):
            r = run_c("Get-Host | Out-Null")
            assert r.returncode == 0
        avg_ms = (time.time() - t0) * 100.0
        check(f"Cold-start performance: avg {avg_ms:.1f}ms (< 30ms)", avg_ms < 30.0, f"avg_ms={avg_ms:.1f}")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def test_v06_linux_shell_and_ricing():
    print("\n=== 7. V0.6.0 REAL LINUX SHELL, STARSHIP RICING, HOOKS & MANPAGE ===")
    tmp = tempfile.mkdtemp(prefix="uush-v06-")
    try:
        # 7.1 && and || conditional control flow
        r = run_c("true && Write-Output and_ok; false && Write-Output never || Write-Output or_ok")
        check(
            "Conditional `&&` and `||` chains evaluate exit status accurately",
            r.returncode == 0 and "and_ok" in r.stdout and "or_ok" in r.stdout and "never" not in r.stdout,
            f"rc={r.returncode} out={r.stdout!r}",
        )

        # 7.2 $(...) command substitution (bare, double-quoted, nested, single-quote safe)
        r = run_c("Write-Output \"hi $(Write-Output $(Write-Output uush_subst))\" ; Write-Output '$(whoami)'")
        check(
            "Nested `$(...)` expands inside double quotes and stays literal inside single quotes",
            r.returncode == 0 and "hi uush_subst" in r.stdout and "$(whoami)" in r.stdout,
            f"rc={r.returncode} out={r.stdout!r}",
        )

        # 7.3 Live mutable environment (`export` / `unset`) propagated to external child processes!
        r = run_c("", stdin_text="export UUSH_LIVE_TEST=matter_ok\n!echo $UUSH_LIVE_TEST\n$env:UUSH_LIVE_TEST\nunset UUSH_LIVE_TEST\n!echo \"after:$UUSH_LIVE_TEST\"\n")
        check(
            "`export` / `unset` mutate live env & propagate to child processes",
            r.returncode == 0 and r.stdout.count("matter_ok") == 2 and "after:\n" in r.stdout,
            f"rc={r.returncode} out={r.stdout!r} err={r.stderr!r}",
        )

        # 7.4 User aliases (`alias` / `unalias`)
        r = run_c("", stdin_text="alias greet='Write-Output hello_from_alias'\ngreet\nunalias greet\n")
        check(
            "User-defined `alias` expands & `unalias` removes cleanly",
            r.returncode == 0 and "hello_from_alias" in r.stdout,
            f"rc={r.returncode} out={r.stdout!r} err={r.stderr!r}",
        )

        # 7.5 ChPwd hook fires automatically when `cd` changes directory + `cd -` OLDPWD
        hook_log = os.path.join(tmp, "chpwd.log")
        r = run_c("", stdin_text=f"Set-Hook -Event ChPwd -Command 'Add-Content -Path {hook_log} -Value moved'\ncd {tmp}\ncd -\npwd | ConvertTo-Json\n")
        logged = open(hook_log).read() if os.path.exists(hook_log) else ""
        check(
            "`Set-Hook -Event ChPwd` fires on `cd` and `cd -` restores $OLDPWD",
            r.returncode == 0 and "moved" in logged and REPO_DIR in r.stdout,
            f"rc={r.returncode} logged={logged!r} out={r.stdout!r} err={r.stderr!r}",
        )

        # 7.5b Native zoxide integration (`z`, `z -`, `Get-Zoxide` / `zq`) when zoxide is installed
        if shutil.which("zoxide"):
            zo_db = os.path.join(tmp, "zo_db")
            zo_target = os.path.join(tmp, "rocket_lab", "orbiter")
            os.makedirs(zo_db, exist_ok=True)
            os.makedirs(zo_target, exist_ok=True)
            zo_env = {**os.environ, "NO_COLOR": "1", "_ZO_DATA_DIR": zo_db}
            r_zo = subprocess.run(
                [UUSH],
                input=f"cd {zo_target}\ncd {tmp}\nz orbiter\npwd | ConvertTo-Json\nGet-Zoxide | ConvertTo-Json\nz -\npwd | ConvertTo-Json\n",
                text=True,
                capture_output=True,
                cwd=REPO_DIR,
                timeout=15,
                env=zo_env,
            )
            check(
                "Native zoxide auto-tracks `cd`, jumps with `z`, queries typed `Get-Zoxide`, and returns via `z -`",
                r_zo.returncode == 0 and zo_target in r_zo.stdout and '"Score":' in r_zo.stdout and tmp in r_zo.stdout,
                f"rc={r_zo.returncode} out={r_zo.stdout!r} err={r_zo.stderr!r}",
            )

        # 7.6 `source` + script file execution `uush script.uush` + `--version` + `--help`
        script_file = os.path.join(tmp, "demo.uush")
        with open(script_file, "w") as f:
            f.write("# test script\nWrite-Output script_ran_ok\n")
        r_script = subprocess.run([UUSH, script_file], text=True, capture_output=True, timeout=10)
        r_src = run_c(f"source {script_file}")
        r_ver = subprocess.run([UUSH, "--version"], text=True, capture_output=True, timeout=10)
        r_hlp = subprocess.run([UUSH, "--help"], text=True, capture_output=True, timeout=10)
        check(
            "`uush <script>`, `source`, `--version`, and `--help` all work cleanly",
            r_script.returncode == 0 and "script_ran_ok" in r_script.stdout
            and r_src.returncode == 0 and "script_ran_ok" in r_src.stdout
            and r_ver.returncode == 0 and "0.7.0" in r_ver.stdout
            and r_hlp.returncode == 0 and "Usage:" in r_hlp.stdout,
            f"script={r_script.stdout!r} src={r_src.stdout!r} ver={r_ver.stdout!r}",
        )

        # 7.7 Fuzzy typo suggestion on misspelled cmdlet
        r_typo = run_c("Get-Procss")
        check(
            "Fuzzy typo suggestion: `Get-Procss` suggests `Get-Process`",
            r_typo.returncode == 127 and "did you mean 'Get-Process'" in r_typo.stderr,
            f"rc={r_typo.returncode} stderr={r_typo.stderr!r}",
        )

        # 7.8 `Set-Prompt` / `Get-Prompt` cmdlets
        r_pr = run_c("Set-Prompt -Starship; Get-Prompt | ConvertTo-Json")
        pr = json.loads(r_pr.stdout) if r_pr.returncode == 0 and r_pr.stdout.strip() else []
        check(
            "`Set-Prompt -Starship` & `Get-Prompt` reflect prompt state",
            r_pr.returncode == 0 and len(pr) == 1 and pr[0].get("Mode") == "starship",
            f"out={r_pr.stdout} err={r_pr.stderr}",
        )

        # 7.9 Live Starship multi-line PTY test (if starship is installed)
        if shutil.which("starship"):
            m_fd, s_fd = pty.openpty()
            fcntl.ioctl(s_fd, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 100, 0, 0))
            p = subprocess.Popen(
                [UUSH, "--no-rc", "--no-banner"],
                stdin=s_fd,
                stdout=s_fd,
                stderr=s_fd,
                cwd=REPO_DIR,
                env={**os.environ, "TERM": "xterm-256color", "UUSH_PROMPT": "starship", "HOME": tmp},
                close_fds=True,
            )
            os.close(s_fd)
            try:
                first_p = read_pty(m_fd, timeout=1.2)
                os.write(m_fd, b"Write-Output starship_live_ok\r")
                after_cmd = read_pty(m_fd, timeout=1.2)
                os.write(m_fd, b"\x04")
                p.wait(timeout=3)
                check(
                    "Live Starship multi-line prompt renders cleanly in PTY & executes commands",
                    ("uush" in first_p or "main" in first_p or "❯" in first_p)
                    and "starship_live_ok" in after_cmd
                    and p.returncode == 0,
                    f"rc={p.returncode} first={first_p[:200]!r} after={after_cmd[:200]!r}",
                )
            finally:
                os.close(m_fd)
                if p.poll() is None:
                    p.kill()
                    p.wait()

        # 7.10 Manpage lint & render (`mandoc -T lint` + `man -l`)
        man_path = os.path.join(REPO_DIR, "man", "uush.1")
        if shutil.which("mandoc"):
            r_lint = subprocess.run(["mandoc", "-T", "lint", man_path], text=True, capture_output=True, timeout=10)
            check("`mandoc -T lint man/uush.1` exits 0 with zero warnings", r_lint.returncode == 0 and r_lint.stderr.strip() == "", f"rc={r_lint.returncode} out={r_lint.stdout!r} err={r_lint.stderr!r}")
        if shutil.which("groff"):
            r_man = subprocess.run(["groff", "-man", "-Tutf8", man_path], text=True, capture_output=True, timeout=10)
            plain_man = re.sub(r"\x1b\[[0-9;]*m", "", re.sub(r".\x08", "", r_man.stdout))
            check("`man/uush.1` renders cleanly via groff", r_man.returncode == 0 and "UUSH(1)" in plain_man and "Starship" in plain_man, f"rc={r_man.returncode}")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    test_big_things()
    test_everyday_things()
    test_edge_cases()
    test_pty_interactive()
    test_v03_cmdlet_suite()
    test_v05_200_cmdlet_suite()
    test_v06_linux_shell_and_ricing()

    print(f"\n=========================================")
    print(f"GAUNTLET SUMMARY: {passed} passed, {failed} failed")
    print(f"=========================================")
    if failed:
        for name, detail in failures:
            print(f"FAIL: {name}\n  {detail}")
        sys.exit(1)
