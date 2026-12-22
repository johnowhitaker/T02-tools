# T02-tools

Print a picture from a Mac to the hackerspace's Phomemo T02 over Bluetooth Low Energy (BLE). No vendor app or system printer queue needed. The Python image encoder also works independently of the Mac sender.

## Print your first picture

1. Check that the roll has paper, close the lid and turn on the T02. Disconnect any phone app using it. If the light is blinking while plugged in, unplug the charging cable and check that the printer stays on.
2. On a Mac with Python 3.9+ and the Xcode Command Line Tools, open Terminal. If Swift is missing, run `xcode-select --install` first.
3. Run these commands. Allow Bluetooth access when prompted.

```sh
git clone https://github.com/johnowhitaker/T02-tools.git
cd T02-tools
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
swiftc T02.swift -o t02
./t02 scan
```

The scan takes ten seconds. Copy the UUID after **T02**. If several printers appear, identify yours by switching it off and scanning again, then turn it back on.

4. Replace the image path and UUID below. The last line uses paper.

```sh
python raster.py "my-picture.png" job.bin
./t02 print YOUR-UUID-HERE job.bin
```

For another session, return to the folder and run `source .venv/bin/activate`. Use `--dither` with photos. For line art, text or QR codes, use the default threshold and design at 384 pixels wide. Transparent areas print white. To replace the sticker on the box, use `box-label.png` as the input image.

**No printer found?** Check Bluetooth permission for your terminal in System Settings, wake the printer and rescan. USB printing timed out on our unit. **Partial print?** Check the paper and battery before retrying. A successful send means the bytes were queued locally. Check the physical print before sending another copy. Use only trusted job files, since they contain raw printer commands.

## Porting notes for developers and coding agents

The following settings worked on one T02 with macOS. Test other firmware and platforms on hardware. Keep image encoding separate from BLE transport so you can compare bytes before using paper.

- Scan by local name `T02`. Our device advertised `AF30` and HID, so filtering for the print service at scan time can hide it. Let the user select the device. Discover services **after** connecting.
- Use service `FF00`, characteristic `FF02`, write without response. Expand short UUIDs as in `0000ff02-0000-1000-8000-00805f9b34fb`. Device identifiers are local to the platform. Never hard-code one.
- Send the entire job in order. Start with chunks of at most 100 bytes, capped at the negotiated write payload. Use 20 bytes if the limit is unknown. Respect flow control and start with 22 ms between writes. Keep the connection open for three seconds after the last chunk. These timings are empirical. Avoid automatic retries after partial writes.
- For iOS, adapt the CoreBluetooth delegate in T02.swift to the app lifecycle and provide a Bluetooth usage description. For Android, handle scan/connect permissions and serialize GATT writes. For Linux, try Bleak with BlueZ. For Web Bluetooth, request the device from a user gesture on HTTPS and include the expanded FF00 UUID in optionalServices. Check browser support before building the UI. These are starting points for untested ports.

### Job layout

| Part | Hex bytes | Meaning |
| --- | --- | --- |
| Start once | `1B 40 1B 61 01` | Initialize and center |
| Each band | `1D 76 30 00 30 00 hL hH` | Normal raster, 48 bytes wide, height in rows |
| Band data | 48 × height bytes | Top to bottom, left to right, most significant bit first, 1 prints black |
| End once | `1B 64 03` | Feed three lines |

Width in bytes and height in rows are unsigned little-endian 16-bit values. Use 192 rows per band and the actual remaining count for the last one. BLE chunks can split bands. The encoder preserves aspect ratio and limits jobs to 4096 scaled rows to prevent accidental long prints.

Run `python -m unittest` offline. A single white row with black pixels at zero-based columns 0, 7 and 8 begins with raster data `81 80` followed by 46 zero bytes. Use `python raster.py box-label.png label.bin` for a larger reference job.

Protocol references include [phomemo-tools](https://github.com/vivier/phomemo-tools) and the [T02 BLE discussion](https://github.com/bitbank2/Thermal_Printer/issues/16). This is an independent project.
