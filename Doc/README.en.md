# Nova IP KVM v2

## Purpose and contents

Nova IP KVM lets an operator view a VGA/PS/2 KVM over a network and send keyboard and mouse input through a separate HID bridge. This is an experimental Windows project. Compatibility depends on the KVM, converters, capture device, driver, bridge and target computer.

- `Client/` contains the GUI client and the PureBasic modules required to build it.
- `Server/` contains the Windows service, the user administration utility, their modules and a configuration example.
- `Firmware/` is reserved for firmware materials; this package does not include PiKVM firmware.
- `LICENSE` contains the project terms, including the restriction on commercial use.

The client uses separate TCP connections for control and video. The server supports one client, captures MJPEG through DirectShow and relays input over a serial port to the PiKVM HID Bridge. Capture-device frames alone do not establish that the target computer is producing a valid video signal.

## Hardware

The project was assembled from these components:

| Component | Purpose |
| --- | --- |
| Nova KNV116D 16-port VGA/PS/2 KVM | Select the target computer and its video output |
| Vention VGA-to-HDMI converter | Convert the KVM VGA output to HDMI |
| Rullz HDMI-to-USB dongle | Capture HDMI as a `USB Video` device |
| First-generation Raspberry Pi Pico, RP2040 | USB CDC-to-PS/2 bridge running the original PiKVM HID Bridge firmware |
| Four-channel BSS138 level shifter | Match the Pico and PS/2 signal levels |
| VGA, HDMI, USB and PS/2 cables | Connect the components |
| 2×PS/2-to-USB adapter | Used for a machine with one PS/2 connector |

The tested capture mode was MJPG at 1360×768 and approximately 30 frames/s; the bridge used COM3 at 115200 8N1. Keyboard and mouse availability depends on connecting each respective input channel to the selected target. Other devices and all 16 channels individually have not been verified.

![Nova KNV116D](knv116d.jpg)

*Nova KNV116D 16-port KVM.*

![Vention VGA to HDMI](vga2hdmi.jpg)

*Vention VGA-to-HDMI converter.*

![Rullz HDMI to USB](hdmi2usb.jpg)

*Rullz HDMI-to-USB capture dongle.*

Check the electrical compatibility of the particular equipment before connecting power or PS/2 lines. The client scan-code table is based on PiKVM `keymap.csv` at commit `6881ef017bd143eeb36338734d95d5509ef5ac80`; the third-party project's rights and terms remain applicable: <https://github.com/pikvm/kvmd>.

## Raspberry Pi Pico and PS/2 wiring

The Pico connects by micro-USB to the computer running the server service and appears as a USB CDC serial port. On the PS/2 side, the bridge connects to the KVM keyboard and mouse ports through a four-channel bidirectional level shifter. Separately, the KVM VGA output passes through the Vention VGA-to-HDMI converter and Rullz HDMI-to-USB dongle to the server.

The table is the **PiKVM HID Bridge reference wiring**, not a continuity-verified pinout of the particular board in the photographs. Check the LV/HV labels and pin order on your own level shifter. Source: [PiKVM Handbook — Pico HID–PS/2 Bridge](https://docs.pikvm.org/pico_hid_bridge/).

| Pico | Shifter LV side | HV side | PS/2 signal |
| --- | --- | --- | --- |
| GP11 | LV1 | HV1 | Keyboard data |
| GP12 | LV2 | HV2 | Keyboard clock |
| GP14 | LV3 | HV3 | Mouse data |
| GP15 | LV4 | HV4 | Mouse clock |
| GP13 | LV | — | Low-voltage reference in the PiKVM diagram |
| GND | GND | GND | Common PS/2 ground |
| — | — | HV | 5 V from PS/2 on the KVM side |

For PS/2 and Bridge modes, the PiKVM guide specifies **GP2 ↔ GND** and **GP5 ↔ GND** jumpers. GPIO names and physical Pico pin numbers are different; consult the board pinout. Identify PS/2 cable wires by continuity testing rather than color.

In the tested setup the **USB VBUS–HV connection was disconnected**, and the shifter's HV side was powered from the Nova. Joining the 5 V rails of different PS/2 ports, backfeeding and restart behavior have not been separately verified. Do not use the photographs as a wiring diagram: check the actual connections, voltages and absence of backfeeding before assembly.

![Pico bridge and level shifter, view 1](RPI_Pico_1.jpg)

![Pico bridge and level shifter, view 2](RPI_Pico_2.jpg)

## Requirements and build

- Windows x64 and PureBasic 6.41 x64.
- The server requires a compatible DirectShow MJPG source, a serial port, and service-account access to the devices and files.
- Open PowerShell at the package root and use the installed x64 compiler. The output EXE paths below are relative to the current directory. Do not use `/CONSOLE` for the GUI client.

```powershell
$pb = 'C:\Program Files\PureBasic\Compilers\pbcompiler.exe'
& $pb .\Client\KVMClientVideo.pb /THREAD /EXE .\KVMClient.exe
& $pb .\Server\KVMServerService.pb /THREAD /CONSOLE /CONSTANT KVMProductionVideo=1 /CONSTANT KVMPhysicalBackend=1 /EXE .\KVMServerService.exe
& $pb .\Server\KVMUser.pb /THREAD /CONSOLE /EXE .\KVMUser.exe
```

Check each command's exit code. Building does not run the programs or install the service. No third-party libraries need to be installed; the project uses Windows and PureBasic libraries.

## Server setup

1. Copy `Server/KVMServer.example.ini` to a working directory as `KVMServer.ini`. Set the local bind address, control and video ports, exact capture-device name and MJPG mode, and COM port. The example listens only on `127.0.0.1`; a network client needs a reachable local server address. Do not open the COM port in more than one application at a time.
2. Run `KVMUser.exe <absolute path to users.ini>` in a local console and choose an application username and password. Password entry is hidden; the file stores a salt, iteration count and derived key. This is a separate application account, not a Windows account. The file is created with permissions for its owner and SYSTEM; the selected service account must be able to access it, the INI, the log and the devices.
3. Check `UsersFile` and the log path in the INI. Relative paths are resolved against the INI directory. Choose the service account and installation method for your environment. The service accepts one argument, the absolute INI path; its SCM name is `NovaKVMServerV2`. `ServiceHost.pbi` implements SCM start and stop rather than an interactive window.
4. Before the first start, agree on camera and COM access and check that neither is in use. Service installation and startup require administrative rights. Inspect the log and stop the service normally. Specific hardware tests and startup without an interactive login require separate verification.

For example, an administrator can register the service for manual startup after substituting verified absolute paths:

```powershell
$binary = '"C:\KVM\KVMServerService.exe" "C:\KVM\KVMServer.ini"'
New-Service -Name 'NovaKVMServerV2' -BinaryPathName $binary -DisplayName 'Nova KVM Server v2' -StartupType Manual
Start-Service NovaKVMServerV2
Get-Service NovaKVMServerV2
# After use:
Stop-Service NovaKVMServerV2
```

This is a command example, not an automatic installer. Check the chosen service account's permissions; enabling automatic startup and verifying it after a reboot are separate steps.

## Where data is stored

**On the server**, file locations are selected during deployment; no fixed directory such as `C:\KVM` is required:

| Data | Location and contents |
| --- | --- |
| `KVMServerService.exe`, `KVMUser.exe` | In a directory chosen by the administrator; the service starts from the path specified when it was registered. |
| `KVMServer.ini` | Its absolute path is passed to the service as an argument. It contains the bind address and ports, capture-device name and mode, COM port, channel names, and user-file and log settings. |
| `users.ini` | Path specified by `[Auth] UsersFile`. It contains usernames, salts, iteration counts and derived verification keys; it does not contain plaintext passwords. A relative path is resolved against the server INI directory. |
| `KVMServer.log` | Path specified by `[Logging] File`; a relative path is resolved against the server INI directory. When enabled, the log contains events, times, client addresses, usernames and diagnostic codes, but not video frame contents, passwords or typed keys. Rotated archives have `.1`, `.2`, etc. suffixes. |
| `users.ini.lock`, `users.ini.tmp-…` | Temporary files next to the user file while `KVMUser` runs. They may remain after an abnormal exit; check that the utility is no longer running before removing them. |

The names `KVMServer.ini`, `users.ini` and `KVMServer.log` are typical examples. Frames and session state are kept in memory while the service runs; the server is not designed to save video recordings or typed text to disk. Windows accounts and the application's user file are separate.

**On the client:** when **Save settings** is selected, `%USERPROFILE%\NovaKVM-v2.ini` contains the server address, control port, video port, username and DPAPI-protected password. Clearing the checkbox deletes that file. Without saved settings, the password and current connection values are used in process memory. The client does not write frames, typed keys or connection history to its own log. The user chooses the EXE location; the settings need not be stored next to it.

## Using the client

Enter the server address, both ports and application credentials, then select **Connect**. **Save settings** stores these values in `NovaKVM-v2.ini` in the Windows user's home directory. The password is protected using Windows DPAPI for the current user on that computer. Clearing the checkbox deletes the settings file. Decryption is not guaranteed after moving the file to another user or computer.

Click the image to request keyboard and mouse capture; right Ctrl+Alt releases input. Capture is also released on loss of focus or video. During explicit capture the client uses a Windows low-level keyboard hook to forward system shortcuts; it removes the hook on focus loss or release. Not every shortcut reserved by Windows can be guaranteed. **Ctrl+Alt+Del** has its own button. The operator must verify the selected channel and the result of an action on the image.

The **OSD** and channel buttons send actions with one click; channel selection is also available without current frames. Video is scaled while preserving its aspect ratio. The pointer is confined to the image during capture; its local position is not the exact absolute position of the remote PS/2 mouse. Use **Disconnect** to close the connection.

## Client screenshots

![No current video signal](Screen1.jpg)

*No current video frames.*

![Computer startup](Screen2.jpg)

*Starting the managed computer.*

![BIOS setup](Screen3.jpg)

*BIOS setup.*

![Normal operation](Screen4.jpg)

*Client during normal operation.*

![OSD over video](Screen5.jpg)

*KVM OSD menu over the video image.*

## Security and limitations

Control and video traffic are not encrypted; use a trusted network or a separately protected tunnel. Authentication uses challenge-response, a derived key and a random salt, but does not replace transport protection. Do not publish `users.ini`, passwords, the local client INI, logs containing personal information, or private network settings.

The client and server attempt to release tracked keys and buttons when capture or connectivity is lost. In the PiKVM PS/2 firmware, Clear alone does not guarantee keyboard release; the code sends individual releases before Clear. A communication failure can leave the target state unknown, and a bridge response does not prove the target acted on it. Long-term stability and all failure scenarios have not been verified.

Use only with the equipment owner's permission. The project is provided without warranty; see [LICENSE](../LICENSE) for the full terms.
