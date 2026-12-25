import CoreBluetooth
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var blePrinterChannel: BlePrinterChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let url = launchOptions?[.url] as? URL {
      DeepLinkBridge.shared.handle(url: url)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    if DeepLinkBridge.shared.handle(url: url) {
      return true
    }
    return super.application(app, open: url, options: options)
  }

  /// مع UIScene بقى الـ FlutterViewController والـ engine الضمني بيتعملوا بعد
  /// didFinishLaunching، فقناة طابعة البلوتوث وقناة رابط الربط pallylm
  /// بتتسجّلوا هنا.
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "pally/library_management/bluetooth_printer",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    let ble = BlePrinterChannel(channel: channel)
    blePrinterChannel = ble
    ble.register()
    let deepLinkChannel = FlutterMethodChannel(
      name: "pally/library_management/deep_link",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    DeepLinkBridge.shared.attach(channel: deepLinkChannel)
  }
}

/// جسر رابط الربط pallylm://hub?url=...&pin=... بين SceneDelegate و Flutter.
final class DeepLinkBridge {
  static let shared = DeepLinkBridge()

  private var channel: FlutterMethodChannel?
  private var pendingLink: String?

  func attach(channel: FlutterMethodChannel) {
    self.channel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "getInitialLink":
        let link = self?.pendingLink
        self?.pendingLink = nil
        result(link)
      case "clearPending":
        self?.pendingLink = nil
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  @discardableResult
  func handle(url: URL?) -> Bool {
    guard let url = url else { return false }
    guard url.scheme?.lowercased() == "pallylm" else { return false }
    guard url.host?.lowercased() == "hub" else { return true }
    let text = url.absoluteString
    pendingLink = text
    if let channel = channel {
      channel.invokeMethod("onDeepLink", arguments: text)
    }
    return true
  }
}

/// طباعة الإيصالات على طابعات البلوتوث الحرارية من نوع BLE على آيفون.
///
/// نفس اسم القناة والأساليب التي يستدعيها كود Dart
/// (lib/services/printing/bluetooth_printer.dart):
///   isSupported / listDevices (مسح BLE) / connect / write / maxWriteLength / disconnect
/// البلوتوث الكلاسيكي (SPP) غير متاح لتطبيقات iOS، لذلك نستخدم CoreBluetooth (BLE).
/// الطابعة لازم تكون من نوع BLE (ESC/POS over BLE)؛ الطابعات الكلاسيكية فقط لن تظهر.
final class BlePrinterChannel: NSObject {
  private let channel: FlutterMethodChannel

  private var central: CBCentralManager!
  private var pendingStateCallbacks: [(CBManagerState) -> Void] = []

  private var knownPeripherals: [String: CBPeripheral] = [:]
  private var advertisedNames: [String: String] = [:]

  private var scanResult: FlutterResult?
  private var scanTimer: Timer?

  private var targetIdentifier: UUID?
  private var connectingPeripheral: CBPeripheral?
  private var connectResult: FlutterResult?
  private var connectTimer: Timer?

  private var activePeripheral: CBPeripheral?
  private var writeCharacteristic: CBCharacteristic?
  private var bestCharacteristic: CBCharacteristic?
  private var bestCharacteristicScore = 0
  private var pendingServices = 0

  private var writeJob: WriteJob?
  private var writeTimer: Timer?

  private final class WriteJob {
    let data: Data
    var offset = 0
    let type: CBCharacteristicWriteType
    let result: FlutterResult

    init(data: Data, type: CBCharacteristicWriteType, result: @escaping FlutterResult) {
      self.data = data
      self.type = type
      self.result = result
    }
  }

  /// خدمات شائعة في طابعات BLE الحرارية (ESC/POS).
  private static let preferredServiceUUIDs: Set<String> = [
    "FF00",
    "FFF0",
    "FFE0",
    "18F0",
    "49535343-FE7D-4AE5-8FA9-9FAFD205E455",
  ]

  /// خصائص الكتابة الشائعة في الطابعات دي.
  private static let preferredWriteUUIDs: Set<String> = [
    "FF01",
    "FF02",
    "FFE1",
    "2AF1",
    "49535343-8841-43F4-A8D4-ECBE34729BB3",
    "49535343-ACA3-481C-91EC-D85E28A60318",
  ]

  init(channel: FlutterMethodChannel) {
    self.channel = channel
    super.init()
    central = CBCentralManager(delegate: self, queue: .main)
  }

  func register() {
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(FlutterError(code: "BLUETOOTH_FAILED", message: "BLUETOOTH_FAILED", details: nil))
        return
      }
      self.handle(call, result)
    }
  }

  // MARK: - Method channel

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "isSupported":
      whenReady { state in
        result(state != .unsupported)
      }
    case "listDevices":
      startScan(result)
    case "connect":
      let args = call.arguments as? [String: Any]
      let address = (args?["address"] as? String) ?? ""
      connect(address, result)
    case "write":
      let args = call.arguments as? [String: Any]
      guard let typed = args?["bytes"] as? FlutterStandardTypedData else {
        result(FlutterError(code: "NO_DATA", message: "BLUETOOTH_FAILED", details: nil))
        return
      }
      write(typed.data, result)
    case "maxWriteLength":
      result(maxWriteLength())
    case "disconnect":
      disconnect()
      result(true)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - State helpers

  private func whenReady(_ block: @escaping (CBManagerState) -> Void) {
    let state = central.state
    if state != .unknown {
      block(state)
    } else {
      pendingStateCallbacks.append(block)
    }
  }

  private func stateError(_ state: CBManagerState) -> FlutterError? {
    switch state {
    case .poweredOn:
      return nil
    case .unauthorized:
      return FlutterError(code: "BLUETOOTH_PERMISSION", message: "BLUETOOTH_PERMISSION", details: nil)
    case .poweredOff:
      return FlutterError(code: "BLUETOOTH_OFF", message: "BLUETOOTH_OFF", details: nil)
    case .unsupported:
      return FlutterError(code: "BLUETOOTH_UNSUPPORTED", message: "BLUETOOTH_UNSUPPORTED", details: nil)
    case .resetting, .unknown:
      return FlutterError(code: "BLUETOOTH_FAILED", message: "BLUETOOTH_FAILED", details: nil)
    @unknown default:
      return FlutterError(code: "BLUETOOTH_FAILED", message: "BLUETOOTH_FAILED", details: nil)
    }
  }

  func centralManagerDidUpdateState(_ central: CBCentralManager) {
    let state = central.state
    let callbacks = pendingStateCallbacks
    pendingStateCallbacks.removeAll()
    for callback in callbacks {
      callback(state)
    }
    if state != .poweredOn {
      if scanResult != nil {
        scanTimer?.invalidate()
        scanTimer = nil
        if central.isScanning {
          central.stopScan()
        }
        let result = scanResult
        scanResult = nil
        result?(stateError(state))
      }
      if connectResult != nil {
        failConnect(errorCode(for: state))
      }
    }
  }

  private func errorCode(for state: CBManagerState) -> String {
    if let error = stateError(state), let message = error.message, !message.isEmpty {
      return message
    }
    return "BLUETOOTH_FAILED"
  }

  // MARK: - Scanning (listDevices)

  private func startScan(_ result: @escaping FlutterResult) {
    whenReady { [weak self] state in
      guard let self = self else { return }
      if let error = self.stateError(state) {
        result(error)
        return
      }
      if self.scanResult != nil {
        result(FlutterError(code: "BLUETOOTH_BUSY", message: "BLUETOOTH_BUSY", details: nil))
        return
      }
      self.scanResult = result
      self.advertisedNames.removeAll()
      self.scanTimer?.invalidate()
      self.scanTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: false) { [weak self] _ in
        self?.finishScan()
      }
      self.central.scanForPeripherals(
        withServices: nil,
        options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
      )
    }
  }

  private func finishScan() {
    scanTimer?.invalidate()
    scanTimer = nil
    if central.isScanning {
      central.stopScan()
    }
    guard let result = scanResult else { return }
    scanResult = nil
    var devices: [[String: String]] = []
    for (identifier, peripheral) in knownPeripherals {
      let name = advertisedNames[identifier] ?? peripheral.name ?? ""
      // الأجهزة اللي من غير اسم غالباً مش طابعات؛ بنسيب بس اللي ليها اسم.
      if name.isEmpty { continue }
      devices.append(["name": name, "address": peripheral.identifier.uuidString])
    }
    devices.sort { ($0["name"] ?? "").lowercased() < ($1["name"] ?? "").lowercased() }
    result(devices)
  }

  // MARK: - Connecting

  private func connect(_ address: String, _ result: @escaping FlutterResult) {
    whenReady { [weak self] state in
      guard let self = self else { return }
      if let error = self.stateError(state) {
        result(error)
        return
      }
      guard let uuid = UUID(uuidString: address) else {
        result(FlutterError(code: "BLUETOOTH_FAILED", message: "BLUETOOTH_FAILED", details: nil))
        return
      }
      if self.connectResult != nil {
        result(FlutterError(code: "BLUETOOTH_BUSY", message: "BLUETOOTH_BUSY", details: nil))
        return
      }
      if let active = self.activePeripheral,
         active.identifier == uuid,
         active.state == .connected,
         self.writeCharacteristic != nil {
        result(true)
        return
      }
      var peripheral = self.knownPeripherals[uuid.uuidString]
      if peripheral == nil {
        peripheral = self.central.retrievePeripherals(withIdentifiers: [uuid]).first
      }
      guard let target = peripheral else {
        result(FlutterError(code: "BLUETOOTH_FAILED", message: "BLUETOOTH_FAILED", details: nil))
        return
      }
      self.disconnectInternal()
      self.targetIdentifier = uuid
      self.connectingPeripheral = target
      self.connectResult = result
      self.knownPeripherals[uuid.uuidString] = target
      target.delegate = self
      self.connectTimer?.invalidate()
      self.connectTimer = Timer.scheduledTimer(withTimeInterval: 10.0, repeats: false) { [weak self] _ in
        self?.failConnect("BLUETOOTH_FAILED")
      }
      self.central.connect(target, options: nil)
    }
  }

  private func failConnect(_ code: String) {
    connectTimer?.invalidate()
    connectTimer = nil
    if let peripheral = connectingPeripheral {
      central.cancelPeripheralConnection(peripheral)
      connectingPeripheral = nil
    }
    targetIdentifier = nil
    bestCharacteristic = nil
    bestCharacteristicScore = 0
    let result = connectResult
    connectResult = nil
    result?(FlutterError(code: code, message: code, details: nil))
  }

  private func finishDiscovery() {
    connectTimer?.invalidate()
    connectTimer = nil
    guard let result = connectResult else { return }
    connectResult = nil
    targetIdentifier = nil
    guard let characteristic = bestCharacteristic, activePeripheral != nil else {
      result(FlutterError(code: "BLUETOOTH_FAILED", message: "BLUETOOTH_FAILED", details: nil))
      disconnectInternal()
      return
    }
    writeCharacteristic = characteristic
    result(true)
  }

  private func maxWriteLength() -> Int {
    guard let peripheral = activePeripheral, let characteristic = writeCharacteristic else {
      return 20
    }
    let type: CBCharacteristicWriteType = writeType(for: characteristic)
    return max(20, peripheral.maximumWriteValueLength(for: type))
  }

  private func writeType(for characteristic: CBCharacteristic) -> CBCharacteristicWriteType {
    return characteristic.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
  }

  // MARK: - Writing

  private func write(_ data: Data, _ result: @escaping FlutterResult) {
    guard let peripheral = activePeripheral,
          let characteristic = writeCharacteristic,
          peripheral.state == .connected else {
      result(FlutterError(code: "NOT_CONNECTED", message: "BLUETOOTH_NOT_CONNECTED", details: nil))
      return
    }
    if writeJob != nil {
      result(FlutterError(code: "BLUETOOTH_BUSY", message: "BLUETOOTH_BUSY", details: nil))
      return
    }
    writeJob = WriteJob(data: data, type: writeType(for: characteristic), result: result)
    pumpWrite()
  }

  private func pumpWrite() {
    writeTimer?.invalidate()
    writeTimer = nil
    guard let job = writeJob else { return }
    guard let peripheral = activePeripheral,
          let characteristic = writeCharacteristic,
          peripheral.state == .connected else {
      failWrite("BLUETOOTH_NOT_CONNECTED")
      return
    }
    if job.offset >= job.data.count {
      writeJob = nil
      job.result(true)
      return
    }
    if job.type == .withoutResponse && !peripheral.canSendWriteWithoutResponse {
      writeTimer = Timer.scheduledTimer(withTimeInterval: 0.03, repeats: false) { [weak self] _ in
        self?.pumpWrite()
      }
      return
    }
    let limit = max(20, peripheral.maximumWriteValueLength(for: job.type))
    let end = min(job.offset + limit, job.data.count)
    let chunk = job.data.subdata(in: job.offset..<end)
    job.offset = end
    peripheral.writeValue(chunk, for: characteristic, type: job.type)
    if job.type == .withoutResponse {
      // مهلة قصيرة بين الحزم حتى مخزن الطابعة ما يفيضش.
      writeTimer = Timer.scheduledTimer(withTimeInterval: 0.02, repeats: false) { [weak self] _ in
        self?.pumpWrite()
      }
    }
    // في حالة .write (مع رد) الـ callback بتاع didWriteValueFor هو اللي بيكمّل.
  }

  private func failWrite(_ code: String) {
    writeTimer?.invalidate()
    writeTimer = nil
    guard let job = writeJob else { return }
    writeJob = nil
    job.result(FlutterError(code: code, message: code, details: nil))
  }

  private func disconnect() {
    failWrite("BLUETOOTH_NOT_CONNECTED")
    disconnectInternal()
  }

  private func disconnectInternal() {
    connectTimer?.invalidate()
    connectTimer = nil
    if let peripheral = connectingPeripheral {
      central.cancelPeripheralConnection(peripheral)
      connectingPeripheral = nil
    }
    if let peripheral = activePeripheral {
      central.cancelPeripheralConnection(peripheral)
    }
    activePeripheral = nil
    writeCharacteristic = nil
    bestCharacteristic = nil
    bestCharacteristicScore = 0
    pendingServices = 0
    targetIdentifier = nil
    if let result = connectResult {
      connectResult = nil
      result(FlutterError(code: "BLUETOOTH_FAILED", message: "BLUETOOTH_FAILED", details: nil))
    }
  }
}

// MARK: - CBCentralManagerDelegate / CBPeripheralDelegate

extension BlePrinterChannel: CBCentralManagerDelegate, CBPeripheralDelegate {
  func centralManager(
    _ central: CBCentralManager,
    didDiscover peripheral: CBPeripheral,
    advertisementData: [String: Any],
    rssi RSSI: NSNumber
  ) {
    guard scanResult != nil else { return }
    let identifier = peripheral.identifier.uuidString
    knownPeripherals[identifier] = peripheral
    if let localName = advertisementData[CBAdvertisementDataLocalNameKey] as? String, !localName.isEmpty {
      advertisedNames[identifier] = localName
    } else if let name = peripheral.name, !name.isEmpty {
      advertisedNames[identifier] = name
    }
  }

  func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
    guard peripheral.identifier == targetIdentifier, connectResult != nil else {
      central.cancelPeripheralConnection(peripheral)
      return
    }
    connectingPeripheral = nil
    activePeripheral = peripheral
    peripheral.delegate = self
    bestCharacteristic = nil
    bestCharacteristicScore = 0
    pendingServices = 0
    peripheral.discoverServices(nil)
  }

  func centralManager(
    _ central: CBCentralManager,
    didFailToConnect peripheral: CBPeripheral,
    error: Error?
  ) {
    if peripheral.identifier == targetIdentifier {
      failConnect("BLUETOOTH_FAILED")
    }
  }

  func centralManager(
    _ central: CBCentralManager,
    didDisconnectPeripheral peripheral: CBPeripheral,
    error: Error?
  ) {
    if activePeripheral?.identifier == peripheral.identifier {
      activePeripheral = nil
      writeCharacteristic = nil
    }
    if connectingPeripheral?.identifier == peripheral.identifier {
      connectingPeripheral = nil
    }
    if writeJob != nil {
      failWrite("BLUETOOTH_NOT_CONNECTED")
    }
    if connectResult != nil && peripheral.identifier == targetIdentifier {
      failConnect("BLUETOOTH_FAILED")
    }
  }

  func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
    guard peripheral.identifier == targetIdentifier else { return }
    if error != nil {
      failConnect("BLUETOOTH_FAILED")
      return
    }
    let services = peripheral.services ?? []
    if services.isEmpty {
      failConnect("BLUETOOTH_FAILED")
      return
    }
    pendingServices = services.count
    for service in services {
      peripheral.discoverCharacteristics(nil, for: service)
    }
  }

  func peripheral(
    _ peripheral: CBPeripheral,
    didDiscoverCharacteristicsFor service: CBService,
    error: Error?
  ) {
    guard peripheral.identifier == targetIdentifier else { return }
    if error == nil {
      let preferredService = BlePrinterChannel.preferredServiceUUIDs.contains(
        service.uuid.uuidString.uppercased()
      )
      for characteristic in service.characteristics ?? [] {
        let canWrite = characteristic.properties.contains(.writeWithoutResponse)
          || characteristic.properties.contains(.write)
        if !canWrite { continue }
        var score = preferredService ? 4 : 1
        if characteristic.properties.contains(.writeWithoutResponse) { score += 2 }
        if BlePrinterChannel.preferredWriteUUIDs.contains(
          characteristic.uuid.uuidString.uppercased()
        ) {
          score += 4
        }
        if score > bestCharacteristicScore {
          bestCharacteristicScore = score
          bestCharacteristic = characteristic
        }
      }
    }
    pendingServices -= 1
    if pendingServices <= 0 {
      finishDiscovery()
    }
  }

  func peripheral(
    _ peripheral: CBPeripheral,
    didWriteValueFor characteristic: CBCharacteristic,
    error: Error?
  ) {
    guard let job = writeJob, job.type == .withResponse else { return }
    if error != nil {
      failWrite("BLUETOOTH_FAILED")
      return
    }
    pumpWrite()
  }

  func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
    if writeJob?.type == .withoutResponse {
      pumpWrite()
    }
  }
}
