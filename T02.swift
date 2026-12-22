import Foundation
import CoreBluetooth

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

let args = CommandLine.arguments
let scanning = args.count == 2 && args[1] == "scan"
if !scanning && !(args.count == 4 && args[1] == "print" && UUID(uuidString: args[2]) != nil) {
    fail("Usage: ./t02 scan  OR  ./t02 print UUID job.bin")
}
let job = scanning ? Data() : try Data(contentsOf: URL(fileURLWithPath: args[3]))
if !scanning && (job.isEmpty || job.count > 200000) { fail("Invalid job size") }

final class Printer: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    var manager: CBCentralManager!
    var device: CBPeripheral?
    var offset = 0
    var seen = Set<UUID>()

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            central.scanForPeripherals(withServices: nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
                if scanning {
                    if self.seen.isEmpty { fail("No T02 found. Check power and other connections.") }
                    exit(0)
                }
                if self.device == nil { fail("Printer not found. Run ./t02 scan again.") }
            }
        case .unknown, .resetting: break
        default: fail("Check Bluetooth power and permission for your terminal.")
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData ad: [String: Any], rssi: NSNumber) {
        let name = ad[CBAdvertisementDataLocalNameKey] as? String ?? p.name
        guard name == "T02", seen.insert(p.identifier).inserted else { return }
        print("T02", p.identifier, rssi, "dBm")
        guard !scanning, device == nil, p.identifier == UUID(uuidString: args[2]) else { return }
        central.stopScan()
        device = p
        p.delegate = self
        central.connect(p)
    }

    func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) {
        p.discoverServices([CBUUID(string: "FF00")])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral,
                        error: Error?) { fail("Connection failed") }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral p: CBPeripheral,
                        error: Error?) { fail("Disconnected after queuing \(offset) bytes") }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil, let service = p.services?.first(where: {
            $0.uuid == CBUUID(string: "FF00")
        }) else { fail("Missing FF00 service") }
        p.discoverCharacteristics([CBUUID(string: "FF02")], for: service)
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor service: CBService,
                    error: Error?) {
        guard error == nil, let ch = service.characteristics?.first(where: {
            $0.uuid == CBUUID(string: "FF02") && $0.properties.contains(.writeWithoutResponse)
        }) else { fail("Missing writable FF02 characteristic") }
        send(p, ch)
    }

    func send(_ p: CBPeripheral, _ ch: CBCharacteristic) {
        if offset == job.count {
            print("Queued \(offset) bytes. Check the paper for confirmation.")
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { exit(0) }
            return
        }
        if p.canSendWriteWithoutResponse {
            let size = min(100, p.maximumWriteValueLength(for: .withoutResponse))
            let end = min(offset + size, job.count)
            p.writeValue(job.subdata(in: offset..<end), for: ch, type: .withoutResponse)
            offset = end
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.022) { self.send(p, ch) }
    }
}

let printer = Printer()
printer.manager = CBCentralManager(delegate: printer, queue: nil)
RunLoop.main.run(until: Date().addingTimeInterval(scanning ? 20 : 45 + Double(job.count) * 0.002))
fail("Timed out after queuing \(printer.offset) bytes")
