<#
.SYNOPSIS
  Keeps the CS2 window from spilling onto a second monitor when playing a
  fullscreen resolution lower than the desktop resolution (4:3 stretched).

.DESCRIPTION
  -Set      saves the current layout, then puts the primary monitor desktop in Width x Height
  -Restore  puts the saved layout back
  -Run      -Set, starts CS2 through Steam, waits for it to exit, then -Restore
  -Show     prints the current layout, changes nothing

  Only documented Win32 display calls are used (EnumDisplaySettingsEx,
  ChangeDisplaySettingsEx). The game process is never opened or modified.
#>
[CmdletBinding(DefaultParameterSetName = 'Show')]
param(
  [Parameter(ParameterSetName = 'Set')][switch]$Set,
  [Parameter(ParameterSetName = 'Restore')][switch]$Restore,
  [Parameter(ParameterSetName = 'Run')][switch]$Run,
  [Parameter(ParameterSetName = 'Show')][switch]$Show,
  [Parameter(ParameterSetName = 'Set')][Parameter(ParameterSetName = 'Run')][int]$Width = 1280,
  [Parameter(ParameterSetName = 'Set')][Parameter(ParameterSetName = 'Run')][int]$Height = 960,
  [string]$StateFile = (Join-Path $env:LOCALAPPDATA 'cs2-desktop-mode.json')
)
$ErrorActionPreference = 'Stop'

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
public class Mode { public string Name, Id; public int X, Y, W, H, Hz, Fixed; }
public static class Display {
  [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)] struct DEVMODE {
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string dmDeviceName;
    public short dmSpecVersion, dmDriverVersion, dmSize, dmDriverExtra; public int dmFields;
    public int X, Y, Orientation, FixedOutput;
    public short dmColor, dmDuplex, dmYResolution, dmTTOption, dmCollate;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string dmFormName;
    public short dmLogPixels; public int Bpp, W, H, Flags, Hz;
    public int a,b,c,d,e,f,g,h; }
  [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)] struct DD {
    public int cb; [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string DeviceName;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst=128)] public string DeviceString; public int StateFlags;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst=128)] public string DeviceID;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst=128)] public string DeviceKey; }
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern bool EnumDisplayDevicesW(string d, int i, ref DD dd, int f);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern bool EnumDisplaySettingsExW(string d, int m, ref DEVMODE dm, int f);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int ChangeDisplaySettingsExW(string d, ref DEVMODE dm, IntPtr h, int f, IntPtr l);
  [DllImport("user32.dll", CharSet=CharSet.Unicode, EntryPoint="ChangeDisplaySettingsExW")] static extern int Commit(string d, IntPtr dm, IntPtr h, int f, IntPtr l);
  const int REGISTRY = -2, FIELDS = 0x20 | 0x80000 | 0x100000 | 0x400000 | 0x20000000;
  static DEVMODE Read(string name, int mode) {
    var dm = new DEVMODE(); dm.dmSize = (short)Marshal.SizeOf(dm);
    return EnumDisplaySettingsExW(name, mode, ref dm, 0) ? dm : new DEVMODE(); }
  // Saved (registry) modes, so the answer is right even while a fullscreen game holds another mode.
  public static List<Mode> Layout() {
    var r = new List<Mode>();
    for (int i = 0;; i++) { var d = new DD(); d.cb = Marshal.SizeOf(d);
      if (!EnumDisplayDevicesW(null, i, ref d, 0)) return r;
      if ((d.StateFlags & 1) == 0) continue;
      var m = Read(d.DeviceName, REGISTRY);
      // Windows can swap the DISPLAYn names after a crash or a driver change; the monitor interface path stays.
      var mon = new DD(); mon.cb = Marshal.SizeOf(mon);
      string id = EnumDisplayDevicesW(d.DeviceName, 0, ref mon, 1) ? mon.DeviceID : "";
      r.Add(new Mode { Name = d.DeviceName, Id = id, X = m.X, Y = m.Y, W = m.W, H = m.H, Hz = m.Hz, Fixed = m.FixedOutput }); } }
  // The wanted refresh rate if the monitor has it at this size, else the highest one, 0 if the size does not exist.
  public static int BestHz(string name, int w, int h, int want) {
    int best = 0;
    for (int i = 0;; i++) { var m = Read(name, i); if (m.dmSize == 0) return best;
      if (m.W != w || m.H != h) continue; if (m.Hz == want) return want; if (m.Hz > best) best = m.Hz; } }
  static int Change(Mode t, int fields, int flag) {
    var m = Read(t.Name, REGISTRY);
    m.X = t.X; m.Y = t.Y; m.W = t.W; m.H = t.H; m.Hz = t.Hz; m.FixedOutput = t.Fixed; m.dmFields = fields;
    return ChangeDisplaySettingsExW(t.Name, ref m, IntPtr.Zero, flag, IntPtr.Zero); }
  // Asks Windows whether it accepts the mode, without applying it. Returns the fields to apply it with.
  public static int Check(Mode t) {
    if (Change(t, FIELDS, 0x2) == 0) return FIELDS;
    // At native resolution Windows refuses the stretched scaling attribute, even when that is what it had saved.
    int rc = Change(t, FIELDS & ~0x20000000, 0x2);
    if (rc != 0) throw new Exception("Windows refused " + t.W + "x" + t.H + "@" + t.Hz + " on " + t.Name + " (code " + rc + ")");
    return FIELDS & ~0x20000000; }
  public static void Apply(Mode[] modes) {
    var fields = Array.ConvertAll(modes, Check);
    for (int i = 0; i < modes.Length; i++) {
      int rc = Change(modes[i], fields[i], 0x1 | 0x10000000);   // CDS_UPDATEREGISTRY | CDS_NORESET
      if (rc != 0) throw new Exception("Windows refused to save the mode of " + modes[i].Name + " (code " + rc + ")"); }
    int c = Commit(null, IntPtr.Zero, IntPtr.Zero, 0, IntPtr.Zero);
    if (c != 0) throw new Exception("Applying the layout failed (code " + c + ")"); }
}
'@

function Show-Layout { [Display]::Layout() | ForEach-Object { "$($_.Name) $($_.W)x$($_.H)@$($_.Hz) at $($_.X),$($_.Y)" } }

# Runs once at the next logon, so a crash during the game does not leave the desktop in the game resolution.
$RunOnce = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce'
function Register-CrashRestore {
  $cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`" -Restore"
  # shortcut: Windows ignores RunOnce commands over 260 characters, move the script to a shorter path if this warns.
  if ($cmd.Length -gt 260) { Write-Warning 'Script path too long: no automatic restore after a crash.'; return }
  if (-not (Test-Path $RunOnce)) { New-Item $RunOnce | Out-Null }
  Set-ItemProperty $RunOnce -Name 'Cs2DesktopRestore' -Value $cmd
}

function Set-GameMode {
  $layout = [Display]::Layout()
  $main = $layout | Where-Object { $_.X -eq 0 -and $_.Y -eq 0 }
  if ($main.W -eq $Width -and $main.H -eq $Height) { 'Primary monitor is already in that mode.'; return }
  $hz = [Display]::BestHz($main.Name, $Width, $Height, $main.Hz)
  if ($hz -eq 0) { throw "$($main.Name) has no ${Width}x${Height} mode. Create it in the NVIDIA Control Panel first." }
  # An existing state file is the real desktop of a run that was cut short: never overwrite it.
  if (-not (Test-Path -LiteralPath $StateFile)) { ConvertTo-Json @($layout) | Set-Content -LiteralPath $StateFile -Encoding utf8 }
  Register-CrashRestore
  $oldW = $main.W; $oldH = $main.H
  foreach ($m in $layout) {
    if ($m.X -ge $oldW) { $m.X -= $oldW - $Width }
    if ($m.Y -ge $oldH) { $m.Y -= $oldH - $Height }
  }
  $main.W = $Width; $main.H = $Height; $main.Hz = $hz
  [Display]::Apply($layout)
}

function Restore-Desktop {
  if (-not (Test-Path -LiteralPath $StateFile)) { 'Nothing to restore.'; return }
  $now = [Display]::Layout()
  $saved = foreach ($s in (Get-Content -LiteralPath $StateFile -Raw | ConvertFrom-Json)) {
    $m = New-Object Mode; foreach ($f in 'Name','X','Y','W','H','Hz','Fixed') { $m.$f = $s.$f }
    $same = @($now | Where-Object { $s.Id -and $_.Id -eq $s.Id })
    if ($same.Count -eq 1) { $m.Name = $same[0].Name }
    $m }
  [Display]::Apply(@($saved))
  Remove-Item -LiteralPath $StateFile
  Remove-ItemProperty $RunOnce -Name 'Cs2DesktopRestore' -ErrorAction SilentlyContinue
}

switch ($PSCmdlet.ParameterSetName) {
  'Set'     { Set-GameMode; Show-Layout }
  'Restore' { Restore-Desktop; Show-Layout }
  'Run' {
    Set-GameMode
    try {
      Start-Process 'steam://rungameid/730'
      $limit = (Get-Date).AddMinutes(5)
      while (-not (Get-Process cs2 -ErrorAction SilentlyContinue)) {
        if ((Get-Date) -gt $limit) { throw 'CS2 did not start within 5 minutes.' }
        Start-Sleep -Seconds 1
      }
      while (Get-Process cs2 -ErrorAction SilentlyContinue) { Start-Sleep -Seconds 2 }
    } finally { Restore-Desktop }
  }
  default { Show-Layout }
}
