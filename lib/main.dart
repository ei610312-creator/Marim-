import 'dart:async';
import 'dart:io';
import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:local_auth/local_auth.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';

const String kDefaultAdminPin = '852852';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AttendanceApp());
}

class AttendanceApp extends StatelessWidget {
  const AttendanceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'سجل الحضور والموقع',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1E3A8A),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      home: const AttendanceHomePage(),
    );
  }
}

class TeamMember {
  final String id;
  final String name;
  final String code;

  TeamMember({
    required this.id,
    required this.name,
    required this.code,
  });

  String get displayLabel => code.trim().isEmpty ? name : '$name ($code)';
}

class AttendanceLog {
  final String memberName;
  final String memberCode;
  final String date;
  final String checkIn;
  final String? checkOut;
  final double latIn;
  final double lngIn;
  final double? latOut;
  final double? lngOut;
  final String? photoInPath;
  final String? photoOutPath;
  final double lateHours;
  final double earlyLeaveHours;
  final double overtimeHours;
  final double sahratHours;

  AttendanceLog({
    required this.memberName,
    required this.memberCode,
    required this.date,
    required this.checkIn,
    this.checkOut,
    required this.latIn,
    required this.lngIn,
    this.latOut,
    this.lngOut,
    this.photoInPath,
    this.photoOutPath,
    required this.lateHours,
    required this.earlyLeaveHours,
    required this.overtimeHours,
    required this.sahratHours,
  });
}

class AttendanceHomePage extends StatefulWidget {
  const AttendanceHomePage({super.key});

  @override
  State<AttendanceHomePage> createState() => _AttendanceHomePageState();
}

class _AttendanceHomePageState extends State<AttendanceHomePage> {
  final LocalAuthentication _auth = LocalAuthentication();
  final ImagePicker _picker = ImagePicker();
  final List<TeamMember> _team = [];
  final List<AttendanceLog> _logs = [];

  String _adminPin = kDefaultAdminPin;
  String? _selectedMemberId;
  bool _busy = false;
  String _status = 'جاهز للتسجيل';
  String _liveLocationText = 'اللوكيشن المباشر: غير ملتقط بعد';
  String _saveFolderPath = '/storage/emulated/0/Download/AttendanceReports';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedPin = prefs.getString('admin_pin');
      final savedPath = prefs.getString('save_folder_path');

      final rawTeam = prefs.getStringList('team_members') ?? [];
      final parsedTeam = <TeamMember>[];
      for (final item in rawTeam) {
        final p = item.split('|');
        if (p.length >= 3) {
          parsedTeam.add(TeamMember(id: p[0], name: p[1], code: p[2]));
        }
      }

      final rawList = prefs.getStringList('attendance_logs') ?? [];
      final parsedLogs = <AttendanceLog>[];
      for (final item in rawList) {
        final parts = item.split('|');
        if (parts.length >= 15) {
          parsedLogs.add(
            AttendanceLog(
              memberName: parts[0],
              memberCode: parts[1],
              date: parts[2],
              checkIn: parts[3],
              checkOut: parts[4].isEmpty ? null : parts[4],
              latIn: double.tryParse(parts[5]) ?? 0.0,
              lngIn: double.tryParse(parts[6]) ?? 0.0,
              latOut: parts[7].isEmpty ? null : double.tryParse(parts[7]),
              lngOut: parts[8].isEmpty ? null : double.tryParse(parts[8]),
              photoInPath: parts[9].isEmpty ? null : parts[9],
              photoOutPath: parts[10].isEmpty ? null : parts[10],
              lateHours: double.tryParse(parts[11]) ?? 0.0,
              earlyLeaveHours: double.tryParse(parts[12]) ?? 0.0,
              overtimeHours: double.tryParse(parts[13]) ?? 0.0,
              sahratHours: double.tryParse(parts[14]) ?? 0.0,
            ),
          );
        }
      }

      if (!mounted) return;
      setState(() {
        if (savedPin != null && savedPin.trim().isNotEmpty) {
          _adminPin = savedPin.trim();
        }
        if (savedPath != null && savedPath.trim().isNotEmpty) {
          _saveFolderPath = savedPath.trim();
        }
        _team
          ..clear()
          ..addAll(parsedTeam);
        if (_team.isNotEmpty &&
            (_selectedMemberId == null ||
                !_team.any((m) => m.id == _selectedMemberId))) {
          _selectedMemberId = _team.first.id;
        }
        _logs
          ..clear()
          ..addAll(parsedLogs);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _status = 'جاهز للتسجيل');
    }
  }

  Future<bool> _verifyAdmin() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('صلاحية المسؤول فقط'),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'أدخل الرقم السري',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim() == _adminPin),
            child: const Text('تأكيد'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (!mounted) return false;
    if (ok != true) {
      setState(() => _status = 'الرقم السري غير صحيح أو مخصص للمسؤول فقط');
      return false;
    }
    return true;
  }

  Future<void> _changeAdminPin() async {
    if (!await _verifyAdmin()) return;
    if (!mounted) return;

    final newPinCtrl = TextEditingController();
    final confirmPinCtrl = TextEditingController();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تغيير الرقم السري للمسؤول'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: newPinCtrl,
              obscureText: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'الرقم السري الجديد',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: confirmPinCtrl,
              obscureText: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'تأكيد الرقم السري الجديد',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              final p1 = newPinCtrl.text.trim();
              final p2 = confirmPinCtrl.text.trim();
              if (p1.length < 4 || p1 != p2) return;
              Navigator.pop(ctx, true);
            },
            child: const Text('حفظ الرقم'),
          ),
        ],
      ),
    );

    final updatedPin = newPinCtrl.text.trim();
    newPinCtrl.dispose();
    confirmPinCtrl.dispose();

    if (saved == true && mounted) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('admin_pin', updatedPin);
      if (!mounted) return;
      setState(() {
        _adminPin = updatedPin;
        _status = 'تم تغيير الرقم السري للمسؤول بنجاح';
      });
    }
  }

  Future<void> _saveTeam() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = _team
        .map((m) => [m.id, m.name, m.code].join('|'))
        .toList();
    await prefs.setStringList('team_members', encoded);
  }

  Future<void> _saveLogs() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = _logs
        .map((e) => [
              e.memberName,
              e.memberCode,
              e.date,
              e.checkIn,
              e.checkOut ?? '',
              e.latIn.toString(),
              e.lngIn.toString(),
              e.latOut?.toString() ?? '',
              e.lngOut?.toString() ?? '',
              e.photoInPath ?? '',
              e.photoOutPath ?? '',
              e.lateHours.toStringAsFixed(2),
              e.earlyLeaveHours.toStringAsFixed(2),
              e.overtimeHours.toStringAsFixed(2),
              e.sahratHours.toStringAsFixed(2),
            ].join('|'))
        .toList();
    await prefs.setStringList('attendance_logs', encoded);
  }

  TeamMember? _getSelectedMember() {
    if (_team.isEmpty) return null;
    for (final m in _team) {
      if (m.id == _selectedMemberId) return m;
    }
    return _team.first;
  }

  Future<void> _openTeamManager() async {
    if (!await _verifyAdmin()) return;
    if (!mounted) return;

    final nameCtrl = TextEditingController();
    final codeCtrl = TextEditingController();

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            Future<void> addMember() async {
              final name = nameCtrl.text.trim();
              final code = codeCtrl.text.trim();
              if (name.isEmpty) return;
              final newMember = TeamMember(
                id: DateTime.now().microsecondsSinceEpoch.toString(),
                name: name,
                code: code.isEmpty ? 'EMP-${_team.length + 1}' : code,
              );
              setState(() {
                _team.add(newMember);
                _selectedMemberId = newMember.id;
              });
              setModalState(() {});
              nameCtrl.clear();
              codeCtrl.clear();
              await _saveTeam();
            }

            Future<void> removeMember(TeamMember m) async {
              setState(() {
                _team.removeWhere((item) => item.id == m.id);
                if (_selectedMemberId == m.id) {
                  _selectedMemberId = _team.isNotEmpty ? _team.first.id : null;
                }
              });
              setModalState(() {});
              await _saveTeam();
            }

            return Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 16,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'إدارة الموظفين (للمسؤول فقط)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: nameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'اسم الموظف',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: codeCtrl,
                          decoration: const InputDecoration(
                            labelText: 'الكود',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: addMember,
                        child: const Text('إضافة'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 260),
                    child: _team.isEmpty
                        ? const Center(child: Text('لا يوجد موظفون مضافون'))
                        : ListView.builder(
                            shrinkWrap: true,
                            itemCount: _team.length,
                            itemBuilder: (context, i) {
                              final m = _team[i];
                              return ListTile(
                                dense: true,
                                leading: const Icon(Icons.person_outline),
                                title: Text(m.name),
                                subtitle: Text('الكود: ${m.code}'),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                                  onPressed: () => removeMember(m),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    nameCtrl.dispose();
    codeCtrl.dispose();
  }

  Future<void> _editStorageLocation() async {
    if (!await _verifyAdmin()) return;
    if (!mounted) return;

    final controller = TextEditingController(text: _saveFolderPath);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('مكان حفظ الملفات (للمسؤول فقط)'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            labelText: 'مسار المجلد',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (result != null && result.isNotEmpty && mounted) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('save_folder_path', result);
      if (!mounted) return;
      setState(() {
        _saveFolderPath = result;
        _status = 'تم حفظ مسار التخزين للمسؤول';
      });
    }
  }

  Future<bool> _verifyBiometric() async {
    try {
      final canCheck = await _auth.canCheckBiometrics;
      final isSupported = await _auth.isDeviceSupported();
      if (!canCheck && !isSupported) {
        return true;
      }
      return await _auth.authenticate(
        localizedReason: 'تأكيد البصمة لإرسال الحضور واللوكيشن المباشر',
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
        ),
      );
    } on PlatformException {
      return false;
    }
  }

  Future<String?> _captureEmployeePhoto(String tag) async {
    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.front,
        imageQuality: 70,
      );
      if (photo == null) return null;

      final appDir = await getApplicationDocumentsDirectory();
      final photosDir = Directory('${appDir.path}/attendance_photos');
      if (!await photosDir.exists()) {
        await photosDir.create(recursive: true);
      }
      final savedFile = File(
        '${photosDir.path}/${tag}_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await File(photo.path).copy(savedFile.path);
      return savedFile.path;
    } catch (_) {
      return null;
    }
  }

  Future<Position?> _getLiveLocation() async {
    var serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      await Geolocator.openLocationSettings();
      serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return null;
      }
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }

    try {
      final freshPos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          timeLimit: Duration(seconds: 15),
        ),
      );
      if (mounted) {
        setState(() {
          _liveLocationText =
              'اللوكيشن المباشر: ${freshPos.latitude.toStringAsFixed(6)}, ${freshPos.longitude.toStringAsFixed(6)} (±${freshPos.accuracy.toStringAsFixed(1)}m)';
        });
      }
      return freshPos;
    } catch (_) {
      final completer = Completer<Position?>();
      final sub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: 0,
        ),
      ).listen(
        (pos) {
          if (!completer.isCompleted) {
            completer.complete(pos);
          }
        },
        onError: (_) {
          if (!completer.isCompleted) {
            completer.complete(null);
          }
        },
      );

      final streamedPos = await completer.future.timeout(
        const Duration(seconds: 15),
        onTimeout: () => null,
      );
      await sub.cancel();

      if (streamedPos != null && mounted) {
        setState(() {
          _liveLocationText =
              'اللوكيشن المباشر: ${streamedPos.latitude.toStringAsFixed(6)}, ${streamedPos.longitude.toStringAsFixed(6)} (±${streamedPos.accuracy.toStringAsFixed(1)}m)';
        });
      }
      return streamedPos;
    }
  }

  String _fmtDate(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  String _fmtTime(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  DateTime? _parseTimeOnDate(String dateStr, String? timeStr) {
    if (timeStr == null || timeStr.isEmpty) return null;
    final dParts = dateStr.split('-');
    final tParts = timeStr.split(':');
    if (dParts.length != 3 || tParts.length != 2) return null;
    return DateTime(
      int.parse(dParts[0]),
      int.parse(dParts[1]),
      int.parse(dParts[2]),
      int.parse(tParts[0]),
      int.parse(tParts[1]),
    );
  }

  double _round2(double v) => double.parse((v < 0 ? 0.0 : v).toStringAsFixed(2));

  Map<String, double> _calculateHours({
    required String dateStr,
    required String checkInStr,
    String? checkOutStr,
  }) {
    final inDt = _parseTimeOnDate(dateStr, checkInStr);
    if (inDt == null) {
      return {'late': 0.0, 'early': 0.0, 'overtime': 0.0, 'sahrat': 0.0};
    }

    final shiftStart = DateTime(inDt.year, inDt.month, inDt.day, 9, 0);
    final graceEnd = DateTime(inDt.year, inDt.month, inDt.day, 9, 15);
    final shiftEnd = DateTime(inDt.year, inDt.month, inDt.day, 17, 0);

    double lateHours = 0.0;
    if (inDt.isAfter(graceEnd)) {
      lateHours = inDt.difference(shiftStart).inMinutes / 60.0;
    }

    double earlyLeaveHours = 0.0;
    double overtimeHours = 0.0;
    double sahratHours = 0.0;

    final outDtRaw = _parseTimeOnDate(dateStr, checkOutStr);
    if (outDtRaw != null) {
      final outDt = outDtRaw.isBefore(inDt)
          ? outDtRaw.add(const Duration(days: 1))
          : outDtRaw;

      if (outDt.isBefore(shiftEnd)) {
        earlyLeaveHours = shiftEnd.difference(outDt).inMinutes / 60.0;
      }

      if (outDt.isAfter(shiftEnd)) {
        overtimeHours = outDt.difference(shiftEnd).inMinutes / 60.0;
      }

      DateTime cursor = inDt;
      int sahratMins = 0;
      while (cursor.isBefore(outDt)) {
        if (cursor.hour >= 21 || cursor.hour < 6) {
          sahratMins++;
        }
        cursor = cursor.add(const Duration(minutes: 1));
      }
      sahratHours = sahratMins / 60.0;
    }

    return {
      'late': _round2(lateHours),
      'early': _round2(earlyLeaveHours),
      'overtime': _round2(overtimeHours),
      'sahrat': _round2(sahratHours),
    };
  }

  Future<void> _recordCheckIn() async {
    if (_busy) return;
    final member = _getSelectedMember();
    if (member == null) {
      setState(() => _status = 'يجب إضافة الموظف أولًا من المسؤول');
      return;
    }

    setState(() {
      _busy = true;
      _status = 'جاري التحقق من البصمة...';
    });

    final ok = await _verifyBiometric();
    if (!ok) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = 'فشل التحقق من البصمة';
      });
      return;
    }

    if (!mounted) return;
    setState(() => _status = 'جاري التقاط صورة الموظف...');
    final photoPath = await _captureEmployeePhoto('${member.code}_in');
    if (photoPath == null) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = 'يجب التقاط صورة الموظف لإتمام التسجيل';
      });
      return;
    }

    if (!mounted) return;
    setState(() => _status = 'جاري التقاط اللوكيشن المباشر (Live GPS)...');
    final pos = await _getLiveLocation();
    if (pos == null) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = 'تعذر التقاط اللوكيشن المباشر — تأكد من تفعيل GPS';
      });
      return;
    }

    final now = DateTime.now();
    final dateStr = _fmtDate(now);
    final timeStr = _fmtTime(now);
    final calc = _calculateHours(
      dateStr: dateStr,
      checkInStr: timeStr,
    );

    final log = AttendanceLog(
      memberName: member.name,
      memberCode: member.code,
      date: dateStr,
      checkIn: timeStr,
      latIn: pos.latitude,
      lngIn: pos.longitude,
      photoInPath: photoPath,
      lateHours: calc['late']!,
      earlyLeaveHours: calc['early']!,
      overtimeHours: calc['overtime']!,
      sahratHours: calc['sahrat']!,
    );

    if (!mounted) return;
    setState(() {
      _logs.insert(0, log);
      _busy = false;
      _status = 'تم تسجيل حضور ${member.name} بالصورة واللوكيشن المباشر ($timeStr)';
    });
    await _saveLogs();
  }

  Future<void> _recordCheckOut() async {
    if (_busy || _logs.isEmpty) return;
    final member = _getSelectedMember();
    if (member == null) return;

    final idx = _logs.indexWhere(
      (r) => r.memberName == member.name && r.checkOut == null,
    );
    final targetIndex = idx != -1 ? idx : 0;

    setState(() {
      _busy = true;
      _status = 'جاري التحقق من البصمة...';
    });

    final ok = await _verifyBiometric();
    if (!ok) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = 'فشل التحقق من البصمة';
      });
      return;
    }

    if (!mounted) return;
    setState(() => _status = 'جاري التقاط صورة الموظف...');
    final photoPath = await _captureEmployeePhoto('${member.code}_out');
    if (photoPath == null) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = 'يجب التقاط صورة الموظف لإتمام الانصراف';
      });
      return;
    }

    if (!mounted) return;
    setState(() => _status = 'جاري التقاط اللوكيشن المباشر (Live GPS)...');
    final pos = await _getLiveLocation();
    if (pos == null) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = 'تعذر التقاط اللوكيشن المباشر — تأكد من تفعيل GPS';
      });
      return;
    }

    final now = DateTime.now();
    final outTimeStr = _fmtTime(now);
    final current = _logs[targetIndex];
    final calc = _calculateHours(
      dateStr: current.date,
      checkInStr: current.checkIn,
      checkOutStr: outTimeStr,
    );

    final updated = AttendanceLog(
      memberName: current.memberName,
      memberCode: current.memberCode,
      date: current.date,
      checkIn: current.checkIn,
      checkOut: outTimeStr,
      latIn: current.latIn,
      lngIn: current.lngIn,
      latOut: pos.latitude,
      lngOut: pos.longitude,
      photoInPath: current.photoInPath,
      photoOutPath: photoPath,
      lateHours: calc['late']!,
      earlyLeaveHours: calc['early']!,
      overtimeHours: calc['overtime']!,
      sahratHours: calc['sahrat']!,
    );

    if (!mounted) return;
    setState(() {
      _logs[targetIndex] = updated;
      _busy = false;
      _status = 'تم تسجيل انصراف ${current.memberName} بالصورة واللوكيشن المباشر ($outTimeStr)';
    });
    await _saveLogs();
  }

  Future<void> _exportExcel() async {
    if (!await _verifyAdmin()) return;
    if (_logs.isEmpty) return;

    final excel = Excel.createExcel();
    const sheetName = 'سجل الحضور';
    final sheet = excel[sheetName];
    if (excel.tables.containsKey('Sheet1')) {
      excel.delete('Sheet1');
    }

    final headerStyle = CellStyle(
      bold: true,
      fontColorHex: ExcelColor.white,
      backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );

    final totalStyle = CellStyle(
      bold: true,
      fontColorHex: ExcelColor.fromHexString('#0F172A'),
      backgroundColorHex: ExcelColor.fromHexString('#DBEAFE'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );

    final cellStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );

    final headers = <String>[
      'م',
      'اسم الموظف',
      'الكود',
      'التاريخ',
      'الوردية',
      'الحالة',
      'وقت الدخول',
      'وقت الخروج',
      'تأخير (ساعة)',
      'انصراف مبكر (ساعة)',
      'إضافي (ساعة)',
      'سهرات (ساعة)',
      'خط عرض الدخول',
      'خط طول الدخول',
      'رابط خرائط الدخول',
      'مسار صورة الدخول',
      'خط عرض الخروج',
      'خط طول الخروج',
      'رابط خرائط الخروج',
      'مسار صورة الخروج',
    ];

    sheet.appendRow(headers.map((h) => TextCellValue(h)).toList());
    for (int c = 0; c < headers.length; c++) {
      final cell = sheet.cell(
        CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0),
      );
      cell.cellStyle = headerStyle;
    }
    sheet.setRowHeight(0, 28);

    double totalLate = 0.0;
    double totalEarly = 0.0;
    double totalOvertime = 0.0;
    double totalSahrat = 0.0;

    for (int i = 0; i < _logs.length; i++) {
      final r = _logs[i];
      totalLate += r.lateHours;
      totalEarly += r.earlyLeaveHours;
      totalOvertime += r.overtimeHours;
      totalSahrat += r.sahratHours;

      final inLink = 'https://maps.google.com/?q=${r.latIn},${r.lngIn}';
      final outLink = (r.latOut != null && r.lngOut != null)
          ? 'https://maps.google.com/?q=${r.latOut},${r.lngOut}'
          : '';
      final statusLabel = r.checkOut != null ? 'مكتمل' : 'لم ينصرف';

      final rowValues = <CellValue>[
        IntCellValue(i + 1),
        TextCellValue(r.memberName),
        TextCellValue(r.memberCode),
        TextCellValue(r.date),
        const TextCellValue('وردية صباحية (09:00-17:00)'),
        TextCellValue(statusLabel),
        TextCellValue(r.checkIn),
        TextCellValue(r.checkOut ?? '-'),
        DoubleCellValue(_round2(r.lateHours)),
        DoubleCellValue(_round2(r.earlyLeaveHours)),
        DoubleCellValue(_round2(r.overtimeHours)),
        DoubleCellValue(_round2(r.sahratHours)),
        DoubleCellValue(r.latIn),
        DoubleCellValue(r.lngIn),
        TextCellValue(inLink),
        TextCellValue(r.photoInPath ?? ''),
        r.latOut != null ? DoubleCellValue(r.latOut!) : TextCellValue('-'),
        r.lngOut != null ? DoubleCellValue(r.lngOut!) : TextCellValue('-'),
        TextCellValue(outLink),
        TextCellValue(r.photoOutPath ?? ''),
      ];

      final rowIndex = i + 1;
      sheet.appendRow(rowValues);
      sheet.setRowHeight(rowIndex, 22);
      for (int c = 0; c < rowValues.length; c++) {
        sheet
            .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: rowIndex))
            .cellStyle = cellStyle;
      }
    }

    final summaryRowIndex = _logs.length + 1;
    final summaryRow = <CellValue>[
      TextCellValue('إجمالي'),
      TextCellValue('${_logs.length} سجل'),
      TextCellValue(''),
      TextCellValue(_fmtDate(DateTime.now())),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      DoubleCellValue(_round2(totalLate)),
      DoubleCellValue(_round2(totalEarly)),
      DoubleCellValue(_round2(totalOvertime)),
      DoubleCellValue(_round2(totalSahrat)),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
    ];
    sheet.appendRow(summaryRow);
    sheet.setRowHeight(summaryRowIndex, 26);
    for (int c = 0; c < summaryRow.length; c++) {
      sheet
          .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: summaryRowIndex))
          .cellStyle = totalStyle;
    }

    const colWidths = <double>[
      8,  // م
      24, // اسم الموظف
      14, // الكود
      15, // التاريخ
      26, // الوردية
      14, // الحالة
      14, // وقت الدخول
      14, // وقت الخروج
      16, // تأخير
      18, // انصراف مبكر
      16, // إضافي
      18, // سهرات
      18, // خط عرض الدخول
      18, // خط طول الدخول
      42, // رابط خرائط الدخول
      38, // مسار صورة الدخول
      18, // خط عرض الخروج
      18, // خط طول الخروج
      42, // رابط خرائط الخروج
      38, // مسار صورة الخروج
    ];
    for (int c = 0; c < colWidths.length; c++) {
      sheet.setColumnWidth(c, colWidths[c]);
    }

    final bytes = excel.encode();
    if (bytes == null) return;

    final fileName = 'attendance_report_${DateTime.now().millisecondsSinceEpoch}.xlsx';
    String savedPath = '';

    try {
      final targetDir = Directory(_saveFolderPath);
      if (!await targetDir.exists()) {
        await targetDir.create(recursive: true);
      }
      final customFile = File('${targetDir.path}/$fileName');
      await customFile.writeAsBytes(bytes, flush: true);
      savedPath = customFile.path;
    } catch (_) {
      final fallbackDir = await getTemporaryDirectory();
      final fallbackFile = File('${fallbackDir.path}/$fileName');
      await fallbackFile.writeAsBytes(bytes, flush: true);
      savedPath = fallbackFile.path;
    }

    if (!mounted) return;
    setState(() => _status = 'تم حفظ شيت الإكسيل للمسؤول: $savedPath');

    await Share.shareXFiles(
      [XFile(savedPath)],
      text: 'تقرير الحضور والموقع (.xlsx)',
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final validSelectedId = _team.any((m) => m.id == _selectedMemberId)
        ? _selectedMemberId
        : null;

    return Scaffold(
      backgroundColor: const Color(0xFFF3F6FB),
      appBar: AppBar(
        title: const Text('سجل الحضور والموقع'),
        centerTitle: true,
        actions: [
          IconButton(
            onPressed: _openTeamManager,
            icon: const Icon(Icons.group_add),
            tooltip: 'إدارة الموظفين (للمسؤول)',
          ),
          IconButton(
            onPressed: _editStorageLocation,
            icon: const Icon(Icons.folder_open),
            tooltip: 'مكان الحفظ (للمسؤول)',
          ),
          IconButton(
            onPressed: _changeAdminPin,
            icon: const Icon(Icons.lock_reset),
            tooltip: 'تغيير الرقم السري (للمسؤول)',
          ),
          IconButton(
            onPressed: _logs.isEmpty ? null : _exportExcel,
            icon: const Icon(Icons.file_download),
            tooltip: 'تصدير Excel (للمسؤول)',
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Card(
              elevation: 0,
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: scheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    DropdownButtonFormField<String>(
                      key: ValueKey(validSelectedId),
                      initialValue: validSelectedId,
                      hint: const Text('اختر اسمك'),
                      decoration: const InputDecoration(
                        labelText: 'الموظف',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                      items: _team
                          .map(
                            (m) => DropdownMenuItem<String>(
                              value: m.id,
                              child: Text(m.displayLabel),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _selectedMemberId = v),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.wb_sunny_outlined, size: 20),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'وردية صباحية (09:00 - 17:00، سماح حتى 09:15) + حساب سهرات تلقائي',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _busy ? null : _recordCheckIn,
                            icon: const Icon(Icons.fingerprint),
                            label: const Text('بصمة حضور'),
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _busy ? null : _recordCheckOut,
                            icon: const Icon(Icons.logout),
                            label: const Text('بصمة انصراف'),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        children: [
                          Text(
                            _status,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _liveLocationText,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11, color: scheme.primary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: _logs.isEmpty
                  ? const Center(child: Text('لا توجد سجلات'))
                  : ListView.builder(
                      itemCount: _logs.length,
                      itemBuilder: (context, idx) {
                        final item = _logs[idx];
                        final activePhoto = item.photoOutPath ?? item.photoInPath;
                        return Card(
                          color: Colors.white,
                          elevation: 0,
                          margin: const EdgeInsets.only(bottom: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(color: scheme.outlineVariant),
                          ),
                          child: ListTile(
                            leading: activePhoto != null && File(activePhoto).existsSync()
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.file(
                                      File(activePhoto),
                                      width: 46,
                                      height: 46,
                                      fit: BoxFit.cover,
                                    ),
                                  )
                                : const Icon(Icons.account_circle, size: 42),
                            title: Text(
                              '${item.memberName} (${item.memberCode}) — ${item.date}',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              'دخول: ${item.checkIn} | خروج: ${item.checkOut ?? '-'}\n'
                              'Live GPS: ${item.latIn.toStringAsFixed(6)}, ${item.lngIn.toStringAsFixed(6)}',
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
