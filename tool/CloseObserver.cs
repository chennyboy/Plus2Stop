using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Threading;

// QA only. Observe the exact child process handle, not its output pipes or PID
// lookup. Keep sampling while PowerShell is confirming close or probing SQLite's
// neighboring lease file. The caller retains the Process until Join returns.
public sealed class CloseObserver {
    [DllImport("kernel32.dll")] static extern uint WaitForSingleObject(IntPtr handle, uint ms);
    [DllImport("kernel32.dll")] static extern void GetSystemTimePreciseAsFileTime(out long time);
    [DllImport("kernel32.dll")] static extern bool GetProcessTimes(IntPtr handle, out long created, out long exited, out long kernel, out long user);
    [DllImport("user32.dll")] static extern bool PostMessageW(IntPtr window, uint message, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr window);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);

    readonly IntPtr process, window;
    readonly uint pid;
    readonly Thread observer;
    readonly ManualResetEventSlim sent = new ManualResetEventSlim();
    readonly Stopwatch watch = new Stopwatch();
    string error;
    public long SentMs, ExitMs, SignalMs, HiddenMs = -1, GoneMs = -1;
    public long ElapsedMs { get { return watch.ElapsedMilliseconds; } }
    static long UnixMs(long time) { return time / 10000 - 11644473600000L; }
    bool Owned() {
        uint owner;
        return GetWindowThreadProcessId(window, out owner) != 0 && owner == pid;
    }
    public CloseObserver(IntPtr handle, IntPtr hwnd, uint id) {
        process = handle; window = hwnd; pid = id;
        if (!Owned() || !IsWindowVisible(window)) throw new InvalidOperationException("Expected launched visible or minimized window");
        observer = new Thread(Observe) { IsBackground = true };
        observer.Start();
        sent.Wait();
        if (error != null) throw new InvalidOperationException(error);
    }
    void Observe() {
        long start;
        GetSystemTimePreciseAsFileTime(out start);
        SentMs = UnixMs(start);
        watch.Start();
        if (!PostMessageW(window, 0x10, IntPtr.Zero, IntPtr.Zero)) error = "WM_CLOSE failed";
        sent.Set();
        if (error != null) return;
        while (ElapsedMs < 20000) {
            // These are first observations, not instantaneous compositor timestamps.
            if (GoneMs < 0) {
                if (!Owned()) GoneMs = ElapsedMs;
                if (HiddenMs < 0 && (GoneMs >= 0 || !IsWindowVisible(window))) HiddenMs = ElapsedMs;
            }
            uint result = WaitForSingleObject(process, GoneMs < 0 ? 4u : 100u);
            if (result == 258) continue; // WAIT_TIMEOUT
            if (result != 0) { error = "Waiting on native process handle failed"; return; }
            SignalMs = ElapsedMs;
            if (GoneMs < 0) GoneMs = SignalMs;
            if (HiddenMs < 0) HiddenMs = SignalMs;
            long created, exited, kernel, user;
            if (!GetProcessTimes(process, out created, out exited, out kernel, out user) || exited <= 0) {
                error = "Windows process exit timestamp unavailable"; return;
            }
            ExitMs = UnixMs(exited);
            return;
        }
        error = "No process signal within 20 s; left running for normal cleanup";
    }
    public void Finish() {
        observer.Join();
        sent.Dispose();
        if (error != null) throw new InvalidOperationException(error);
    }
}
