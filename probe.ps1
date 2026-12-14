<#
.SYNOPSIS
  Tells whether the CS2 window is larger than the monitor it runs on. Changes nothing.

.DESCRIPTION
  Start CS2, run this script, then switch back to the game for a few seconds.
  It prints a line each time the window or the display mode changes, with a verdict:
    SPILL      the window is larger than the current display mode: this is the bug
    OK         window and display mode have the same size
    MINIMIZED  the game is not on screen, nothing to conclude
#>
param([int]$Seconds = 60)
$ErrorActionPreference = 'Stop'

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class Probe {
  [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
  [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)] struct DEVMODE {
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string dmDeviceName;
    public short dmSpecVersion, dmDriverVersion, dmSize, dmDriverExtra; public int dmFields;
    public int X, Y, Orientation, FixedOutput;
    public short dmColor, dmDuplex, dmYResolution, dmTTOption, dmCollate;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string dmFormName;
    public short dmLogPixels; public int Bpp, W, H, Flags, Hz;
    public int a,b,c,d,e,f,g,h; }
  [DllImport("user32.dll")] static extern bool SetProcessDpiAwarenessContext(IntPtr v);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern IntPtr FindWindowW(string cls, string title);
  [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern bool EnumDisplaySettingsW(string d, int m, ref DEVMODE dm);
  // Without this, Windows may return scaled coordinates instead of real pixels.
  public static void Init() { SetProcessDpiAwarenessContext((IntPtr)(-4)); }
  public static string Read() {
    IntPtr h = FindWindowW(null, "Counter-Strike 2");
    if (h == IntPtr.Zero) return "CS2 is not running";
    var dm = new DEVMODE(); dm.dmSize = (short)Marshal.SizeOf(dm);
    EnumDisplaySettingsW(null, -1, ref dm);   // null = display of the calling thread, the primary monitor here
    string mode = "display " + dm.W + "x" + dm.H + "@" + dm.Hz;
    if (IsIconic(h)) return "MINIMIZED  " + mode;
    RECT r; GetWindowRect(h, out r); int w = r.R - r.L, hgt = r.B - r.T;
    string size = "window " + w + "x" + hgt + " at " + r.L + "," + r.T;
    return (w > dm.W || hgt > dm.H ? "SPILL      " : "OK         ") + mode + "  " + size; }
}
'@

[Probe]::Init()
$last = ''; $end = (Get-Date).AddSeconds($Seconds)
while ((Get-Date) -lt $end) {
  $now = [Probe]::Read()
  if ($now -ne $last) { "$(Get-Date -Format HH:mm:ss.f)  $now"; $last = $now }
  Start-Sleep -Milliseconds 300
}
