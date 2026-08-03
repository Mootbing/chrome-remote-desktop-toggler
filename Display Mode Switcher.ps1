$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class DisplayMode {
    private const int ENUM_CURRENT_SETTINGS = -1;
    private const int DM_PELSWIDTH = 0x80000;
    private const int DM_PELSHEIGHT = 0x100000;
    private const int CDS_UPDATEREGISTRY = 0x01;
    private const int CDS_TEST = 0x02;

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct DEVMODE {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
        public short dmSpecVersion, dmDriverVersion, dmSize, dmDriverExtra;
        public int dmFields;
        public int dmPositionX, dmPositionY, dmDisplayOrientation, dmDisplayFixedOutput;
        public short dmColor, dmDuplex, dmYResolution, dmTTOption, dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
        public short dmLogPixels;
        public int dmBitsPerPel, dmPelsWidth, dmPelsHeight, dmDisplayFlags, dmDisplayFrequency;
        public int dmICMMethod, dmICMIntent, dmMediaType, dmDitherType;
        public int dmReserved1, dmReserved2, dmPanningWidth, dmPanningHeight;
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern bool EnumDisplaySettings(string deviceName, int modeNum, ref DEVMODE devMode);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int ChangeDisplaySettings(ref DEVMODE devMode, int flags);

    private static DEVMODE CurrentMode() {
        DEVMODE mode = new DEVMODE();
        mode.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
        if (!EnumDisplaySettings(null, ENUM_CURRENT_SETTINGS, ref mode))
            throw new InvalidOperationException("Windows could not read the primary display settings.");
        return mode;
    }

    public static string Current() {
        DEVMODE mode = CurrentMode();
        return mode.dmPelsWidth + " x " + mode.dmPelsHeight;
    }

    public static bool Supports(int width, int height) {
        for (int index = 0; ; index++) {
            DEVMODE mode = new DEVMODE();
            mode.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
            if (!EnumDisplaySettings(null, index, ref mode)) return false;
            if (mode.dmPelsWidth == width && mode.dmPelsHeight == height) return true;
        }
    }

    public static void Set(int width, int height) {
        DEVMODE mode = CurrentMode();
        mode.dmPelsWidth = width;
        mode.dmPelsHeight = height;
        mode.dmFields = DM_PELSWIDTH | DM_PELSHEIGHT;
        int test = ChangeDisplaySettings(ref mode, CDS_TEST);
        if (test != 0)
            throw new InvalidOperationException(width + " x " + height + " is not supported (Windows code " + test + ").");
        int result = ChangeDisplaySettings(ref mode, CDS_UPDATEREGISTRY);
        if (result != 0)
            throw new InvalidOperationException("Windows could not change resolution (code " + result + ").");
    }
}

public static class AudioMute {
    private enum EDataFlow { Render, Capture, All }
    private enum ERole { Console, Multimedia, Communications }

    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
    private class MMDeviceEnumerator { }

    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IMMDeviceEnumerator {
        [PreserveSig] int EnumAudioEndpoints(EDataFlow dataFlow, uint stateMask, out IntPtr devices);
        [PreserveSig] int GetDefaultAudioEndpoint(EDataFlow dataFlow, ERole role, out IMMDevice device);
    }

    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IMMDevice {
        [PreserveSig] int Activate(ref Guid iid, int clsCtx, IntPtr activationParams, [MarshalAs(UnmanagedType.IUnknown)] out object instance);
    }

    [ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IAudioEndpointVolume {
        [PreserveSig] int RegisterControlChangeNotify(IntPtr notify);
        [PreserveSig] int UnregisterControlChangeNotify(IntPtr notify);
        [PreserveSig] int GetChannelCount(out uint count);
        [PreserveSig] int SetMasterVolumeLevel(float level, ref Guid context);
        [PreserveSig] int SetMasterVolumeLevelScalar(float level, ref Guid context);
        [PreserveSig] int GetMasterVolumeLevel(out float level);
        [PreserveSig] int GetMasterVolumeLevelScalar(out float level);
        [PreserveSig] int SetChannelVolumeLevel(uint channel, float level, ref Guid context);
        [PreserveSig] int SetChannelVolumeLevelScalar(uint channel, float level, ref Guid context);
        [PreserveSig] int GetChannelVolumeLevel(uint channel, out float level);
        [PreserveSig] int GetChannelVolumeLevelScalar(uint channel, out float level);
        [PreserveSig] int SetMute([MarshalAs(UnmanagedType.Bool)] bool mute, ref Guid context);
    }

    public static void Mute() {
        IMMDeviceEnumerator enumerator = (IMMDeviceEnumerator)new MMDeviceEnumerator();
        IMMDevice device;
        Marshal.ThrowExceptionForHR(enumerator.GetDefaultAudioEndpoint(EDataFlow.Render, ERole.Multimedia, out device));
        Guid iid = typeof(IAudioEndpointVolume).GUID;
        object instance;
        Marshal.ThrowExceptionForHR(device.Activate(ref iid, 23, IntPtr.Zero, out instance));
        IAudioEndpointVolume volume = (IAudioEndpointVolume)instance;
        Guid context = Guid.Empty;
        Marshal.ThrowExceptionForHR(volume.SetMute(true, ref context));
        Marshal.ReleaseComObject(volume);
        Marshal.ReleaseComObject(device);
        Marshal.ReleaseComObject(enumerator);
    }
}
'@

function Set-Brightness([byte]$Percent) {
    $methods = @(Get-CimInstance -Namespace root/WMI -ClassName WmiMonitorBrightnessMethods -ErrorAction SilentlyContinue)
    if ($methods.Count -eq 0) { return $false }
    foreach ($method in $methods) {
        Invoke-CimMethod -InputObject $method -MethodName WmiSetBrightness `
            -Arguments @{ Timeout = [uint32]1; Brightness = $Percent } -ErrorAction Stop | Out-Null
    }
    return $true
}

$form = New-Object System.Windows.Forms.Form
$form.Text = 'Display Presets'
$form.ClientSize = New-Object System.Drawing.Size(500, 230)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.MinimizeBox = $false
$form.Font = New-Object System.Drawing.Font('Segoe UI', 10)

$title = New-Object System.Windows.Forms.Label
$title.Text = 'Choose a display preset'
$title.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 15)
$title.AutoSize = $true
$title.Location = New-Object System.Drawing.Point(22, 18)
$form.Controls.Add($title)

$current = New-Object System.Windows.Forms.Label
$current.AutoSize = $true
$current.Location = New-Object System.Drawing.Point(25, 53)
$form.Controls.Add($current)

$status = New-Object System.Windows.Forms.Label
$status.AutoSize = $false
$status.Size = New-Object System.Drawing.Size(452, 55)
$status.Location = New-Object System.Drawing.Point(25, 165)
$status.ForeColor = [System.Drawing.Color]::DimGray
$form.Controls.Add($status)

function Update-Current {
    $current.Text = "Current resolution: $([DisplayMode]::Current())"
}

function Apply-Preset([int]$Width, [int]$Height, [byte]$Brightness) {
    $form.UseWaitCursor = $true
    $status.ForeColor = [System.Drawing.Color]::DimGray
    $status.Text = 'Applying preset...'
    $form.Refresh()
    try {
        [DisplayMode]::Set($Width, $Height)
        try { $brightnessWorked = Set-Brightness $Brightness } catch { $brightnessWorked = $false }
        try { [AudioMute]::Mute(); $muteWorked = $true } catch { $muteWorked = $false }
        Update-Current
        $brightnessText = if ($brightnessWorked) { "$Brightness% brightness" } else { 'brightness unchanged (display does not expose software control)' }
        $muteText = if ($muteWorked) { 'audio muted' } else { 'audio mute failed' }
        $status.ForeColor = if ($brightnessWorked -and $muteWorked) { [System.Drawing.Color]::DarkGreen } else { [System.Drawing.Color]::DarkOrange }
        $status.Text = "Applied: $Width x $Height, Windows scaling unchanged, $brightnessText, $muteText.`r`nUse the normal Windows Display slider to set scaling to 200% once."
    }
    catch {
        $status.ForeColor = [System.Drawing.Color]::Firebrick
        $status.Text = "Could not apply the preset: $($_.Exception.Message)"
    }
    finally {
        $form.UseWaitCursor = $false
    }
}

$fourK = New-Object System.Windows.Forms.Button
$fourK.Text = "3840 x 2400`r`n25% brightness + mute"
$fourK.Size = New-Object System.Drawing.Size(218, 70)
$fourK.Location = New-Object System.Drawing.Point(25, 82)
$fourK.Add_Click({ Apply-Preset 3840 2400 25 })
$form.Controls.Add($fourK)

$low = New-Object System.Windows.Forms.Button
$low.Text = "2560 x 1600`r`nMinimum brightness + mute"
$low.Size = New-Object System.Drawing.Size(218, 70)
$low.Location = New-Object System.Drawing.Point(257, 82)
$low.Add_Click({ Apply-Preset 2560 1600 0 })
$form.Controls.Add($low)

Update-Current
$status.Text = 'Scaling is left untouched. Both presets adjust resolution and brightness, then force mute.'
[void]$form.ShowDialog()
