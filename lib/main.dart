
import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:developer' as developer;

void main() {
  // Make sure FlutterBluePlus is initialized
  FlutterBluePlus.setLogLevel(LogLevel.verbose, color: true);
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final TextTheme appTextTheme = TextTheme(
      displayLarge: GoogleFonts.oswald(fontSize: 57, fontWeight: FontWeight.bold),
      titleLarge: GoogleFonts.roboto(fontSize: 22, fontWeight: FontWeight.w500),
      bodyMedium: GoogleFonts.openSans(fontSize: 14),
      labelLarge: GoogleFonts.roboto(fontSize: 16, fontWeight: FontWeight.w500),
    );

    return MaterialApp(
      title: 'ESP32 LoRa Tracker',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.deepPurple,
          brightness: Brightness.light,
        ),
        textTheme: appTextTheme,
        appBarTheme: AppBarTheme(
          backgroundColor: Colors.deepPurple,
          foregroundColor: Colors.white,
          titleTextStyle: GoogleFonts.oswald(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            foregroundColor: Colors.white,
            backgroundColor: Colors.deepPurple,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            textStyle: GoogleFonts.roboto(fontSize: 16, fontWeight: FontWeight.w500),
          ),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.deepPurple,
          brightness: Brightness.dark,
        ),
        textTheme: appTextTheme,
      ),
      themeMode: ThemeMode.system,
      home: const TrackerScreen(),
    );
  }
}

class TrackerScreen extends StatefulWidget {
  const TrackerScreen({super.key});

  @override
  State<TrackerScreen> createState() => _TrackerScreenState();
}

class _TrackerScreenState extends State<TrackerScreen> {
  // --- UI State ---
  String _connectionStatus = 'Desconectado';
  String _deviceName = 'N/A';
  int _batteryLevel = 0;
  LatLng _currentPosition = const LatLng(0, 0);
  bool _isScanning = false;
  final MapController _mapController = MapController();
  String _diagnosticMessage = 'Presiona el botón para buscar';

  // --- Bluetooth Logic ---
  final Guid _nordicUartService = Guid("6E400001-B5A3-F393-E0A9-E50E24DCCA9E");
  final Guid _txCharacteristicUuid = Guid("6E400003-B5A3-F393-E0A9-E50E24DCCA9E");

  StreamSubscription<BluetoothAdapterState>? _adapterStateSubscription;
  StreamSubscription<List<ScanResult>>? _scanSubscription;
  StreamSubscription<BluetoothConnectionState>? _connectionSubscription;
  StreamSubscription<List<int>>? _dataSubscription;

  BluetoothDevice? _connectedDevice;
  List<ScanResult> _scanResults = [];

  @override
  void initState() {
    super.initState();
    _adapterStateSubscription = FlutterBluePlus.adapterState.listen((state) {
      if (mounted) {
        setState(() {
          if (state == BluetoothAdapterState.on) {
            _diagnosticMessage = 'Bluetooth encendido. ¡Listo para escanear!';
          } else {
            _diagnosticMessage = 'Bluetooth está apagado. Por favor, enciéndelo.';
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _adapterStateSubscription?.cancel();
    _scanSubscription?.cancel();
    _connectionSubscription?.cancel();
    _dataSubscription?.cancel();
    _connectedDevice?.disconnect();
    FlutterBluePlus.stopScan();
    super.dispose();
  }

  Future<bool> _checkPermissions() async {
    // Check for Location Service
    if (await Permission.location.isDenied || await Permission.location.isPermanentlyDenied) {
        if(mounted) setState(() => _diagnosticMessage = 'Se requiere permiso de ubicación para buscar dispositivos BLE.');
        await Permission.location.request();
    }
    
    if (await Permission.location.serviceStatus.isDisabled) {
        if(mounted) setState(() => _diagnosticMessage = 'Los servicios de ubicación están desactivados. Por favor, actívalos.');
        // Optionally, prompt user to open settings
        return false;
    }

    // Check for Bluetooth Permissions
    Map<Permission, PermissionStatus> statuses;
    if (Platform.isAndroid) {
      statuses = await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
      ].request();
    } else { // iOS and others
        statuses = await [Permission.bluetooth].request();
    }
    
    bool allGranted = statuses.values.every((status) => status.isGranted);

    if (!allGranted) {
      if(mounted) setState(() => _diagnosticMessage = 'Los permisos de Bluetooth son necesarios para continuar.');
    }
    
    return allGranted;
  }

  Future<void> _startScan() async {
    if (_isScanning) return;

    bool permissionsGranted = await _checkPermissions();
    if (!permissionsGranted) {
        developer.log("No se concedieron los permisos necesarios.", name: "TrackerScreen");
        return;
    }
    
    if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
        setState(() => _diagnosticMessage = "El Bluetooth no está encendido.");
        developer.log("El Bluetooth no está encendido.", name: "TrackerScreen");
        return;
    }

    setState(() {
      _isScanning = true;
      _connectionStatus = 'Escaneando...';
      _diagnosticMessage = 'Buscando dispositivos...';
      _scanResults = [];
    });
    
    developer.log("Iniciando escaneo BLE...", name: "TrackerScreen");

    _scanSubscription = FlutterBluePlus.scanResults.listen((results) {
      developer.log("Resultados de escaneo recibidos: ${results.length}", name: "TrackerScreen");
      for (ScanResult r in results) {
        if (r.device.platformName.isNotEmpty && !_scanResults.any((e) => e.device.remoteId == r.device.remoteId)) {
           developer.log('Dispositivo encontrado: ${r.device.platformName} (${r.device.remoteId})', name: "TrackerScreen");
           if (mounted) setState(() => _scanResults.add(r));
        }
      }
    }, onError: (e) {
      developer.log("Error de escaneo: $e", name: "TrackerScreen");
      _stopScan('Error de escaneo');
    });

    await FlutterBluePlus.startScan(timeout: const Duration(seconds: 5));
    
    _stopScan('Escaneo finalizado');
    _showDeviceSelectionDialog();
  }

  void _stopScan(String reason) {
    FlutterBluePlus.stopScan();
    if (mounted) {
      setState(() {
        _isScanning = false;
        _diagnosticMessage = reason;
      });
    }
  }

  void _showDeviceSelectionDialog() {
    if (_scanResults.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('No se encontraron dispositivos. Asegúrate de que tu ESP32 esté encendido y cerca.'),
            backgroundColor: Colors.red,
        ));
        return;
    }

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Dispositivos Encontrados'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: _scanResults.length,
              itemBuilder: (context, index) {
                final result = _scanResults[index];
                return ListTile(
                  title: Text(result.device.platformName),
                  subtitle: Text(result.device.remoteId.toString()),
                  onTap: () {
                    Navigator.of(context).pop();
                    _connect(result.device);
                  },
                );
              },
            ),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('Cancelar'),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        );
      },
    );
  }

  Future<void> _connect(BluetoothDevice device) async {
    // ... (El resto de la lógica de conexión, descubrimiento y datos permanece igual)
    if (mounted) {
      setState(() => _connectionStatus = 'Conectando a ${device.platformName}...');
    }

    _connectionSubscription?.cancel();
    _connectionSubscription = device.connectionState.listen((state) async {
      if (state == BluetoothConnectionState.connected) {
        _connectedDevice = device;
        if (mounted) {
          setState(() {
            _connectionStatus = 'Conectado a ${device.platformName}';
            _diagnosticMessage = 'Conexión exitosa.';
          });
        }
        await _discoverServices(device);
      } else if (state == BluetoothConnectionState.disconnected) {
        if (mounted) {
          setState(() {
            _connectionStatus = 'Desconectado';
            _deviceName = 'N/A';
            _batteryLevel = 0;
            _diagnosticMessage = 'Dispositivo desconectado.';
          });
        }
        _dataSubscription?.cancel();
        _connectedDevice = null;
      }
    }, onError: (e) {
       developer.log("Error de conexión: $e", name: "TrackerScreen");
       if (mounted) setState(() => _connectionStatus = 'Error de conexión');
    });

    await device.connect(timeout: const Duration(seconds: 15)).catchError((e) {
      developer.log("Error al conectar: $e", name: "TrackerScreen");
      if (mounted) setState(() => _connectionStatus = "Error de conexión");
    });
  }

  Future<void> _discoverServices(BluetoothDevice device) async {
    try {
      List<BluetoothService> services = await device.discoverServices();
      var uartService = services.firstWhere((s) => s.uuid == _nordicUartService, orElse: () => throw "Servicio UART no encontrado");
      var txCharacteristic = uartService.characteristics.firstWhere((c) => c.uuid == _txCharacteristicUuid, orElse: () => throw "Característica TX no encontrada");
      _subscribeToCharacteristic(txCharacteristic);
    } catch (e) {
      developer.log("Error al descubrir servicios: $e", name: "TrackerScreen");
      if(mounted) setState(() => _diagnosticMessage = e.toString());
      _disconnect();
    }
  }

  void _subscribeToCharacteristic(BluetoothCharacteristic characteristic) {
    _dataSubscription?.cancel();
    _dataSubscription = characteristic.onValueReceived.listen((value) {
      String dataString = utf8.decode(value, allowMalformed: true);
      _parseData(dataString);
    });
    characteristic.setNotifyValue(true);
  }

  void _parseData(String data) {
    developer.log("Datos recibidos: $data", name: 'com.example.myapp.tracker');
    try {
      final parts = data.trim().split(':');
      if (parts.length == 2) {
        final name = parts[0];
        final values = parts[1].split(',');
        if (values.length == 3) {
          final lat = double.tryParse(values[0]);
          final lon = double.tryParse(values[1]);
          final bat = int.tryParse(values[2]);

          if (lat != null && lon != null && bat != null && mounted) {
            setState(() {
              _deviceName = name;
              _batteryLevel = bat;
              _currentPosition = LatLng(lat, lon);
            });
            _mapController.move(_currentPosition, 15.0);
          }
        }
      }
    } catch (e, s) {
      developer.log("Error al parsear datos", name: 'com.example.myapp.tracker', error: e, stackTrace: s);
    }
  }

  void _disconnect() {
    _connectedDevice?.disconnect();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tracker LoRa'), centerTitle: true),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _currentPosition,
              initialZoom: 5.0,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                subdomains: const ['a', 'b', 'c'],
              ),
              MarkerLayer(
                markers: [
                  if (_currentPosition.latitude != 0 || _currentPosition.longitude != 0)
                    Marker(
                      width: 80.0,
                      height: 80.0,
                      point: _currentPosition,
                      child: const Icon(Icons.location_pin, color: Colors.red, size: 40.0),
                    ),
                ],
              ),
            ],
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Card(
              margin: const EdgeInsets.all(16.0),
              elevation: 8.0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Diagnóstico: $_diagnosticMessage', // Mensaje de diagnóstico
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontStyle: FontStyle.italic),
                    ),
                    const Divider(height: 20),
                    Text(
                      'Estado: $_connectionStatus',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: _connectedDevice?.isConnected ?? false ? Colors.green.shade700 : Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 12.0),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Dispositivo: $_deviceName', style: Theme.of(context).textTheme.bodyMedium),
                        Text('Batería: $_batteryLevel%', style: Theme.of(context).textTheme.bodyMedium),
                      ],
                    ),
                    const SizedBox(height: 8.0),
                    Text(
                      'Posición: ${_currentPosition.latitude.toStringAsFixed(5)}, ${_currentPosition.longitude.toStringAsFixed(5)}',
                       style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 16.0),
                    if (_connectedDevice != null)
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _disconnect,
                          icon: const Icon(Icons.bluetooth_disabled),
                          label: const Text('Desconectar'),
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                        ),
                      )
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _startScan,
        tooltip: 'Buscar Dispositivo',
        child: _isScanning
            ? const CircularProgressIndicator(strokeWidth: 3.0, valueColor: AlwaysStoppedAnimation<Color>(Colors.white))
            : const Icon(Icons.bluetooth_searching),
      ),
    );
  }
}
