import 'dart:io';
import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:local_auth/local_auth.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';

void main() {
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
  final bool eveningShift;
  final double latIn;
  final double lngIn;
  final double? latOut;
  final double? lngOut;
  final double lateHours;
  final double earlyLeaveHours;
  final double overtimeHours;
  final double nightHours;

  AttendanceLog({
    required this.memberName,
    required this.memberCode,
    required this.date,
    required this.checkIn,
    this.checkOut,
    required this.eveningShift,
    required this.latIn,
    required this.lngIn,
    this.latOut,
    this.lngOut,
    required this.lateHours,
    required this.earlyLeaveHours,
    required this.overtimeHours,
    required this.nightHours,
  });
}

class AttendanceHomePage extends StatefulWidget {
  const AttendanceHomePage({super.key});

  @override
  State<AttendanceHomePage> createState() => _AttendanceHomePageState();
}

class _AttendanceHomePageState extends State<AttendanceHomePage> {
  final LocalAuthentication _auth = LocalAuthentication();
  final List<TeamMember> _team = [];
  final List<AttendanceLog> _logs = [];

  String? _selectedMemberId;
  bool _eveningShift = false;
  bool _busy = false;
  String _status = 'جاهز لتسجيل الحضور والانصراف';
  String _saveFolderPath = '/storage/emulated/0/Download/AttendanceReports';

  @override
  void initState() {
    super.initState();
    _loadSettingsAndData();
  }

  Future<void> _loadSettingsAndData() async {
    final prefs = await SharedPreferences.getInstance();
    final savedPath = prefs.getString('save_folder_path');

    final rawTeam = prefs.getStringList('team_members') ?? [];
    final parsedTeam = <TeamMember>[];
    for (final item in rawTeam) {
      final p = item.split('|');
      if (p.length >= 3) {
        parsedTeam.add(TeamMember(id: p[0], name: p[1], code: p[2]));
      }
    }

    if (parsedTeam.isEmpty) {
      parsedTeam.add(
        TeamMember(
          id: 'default_1',
          name: 'موظف الموقع',
          code: 'EMP-01',
        ),
      );
    }

    final rawList = prefs.getStringList('attendance_logs') ?? [];
    final parsedLogs = <AttendanceLog>[];
    for (final item in rawList) {
      final parts = item.split('|');
      if (parts.length >= 14) {
        parsedLogs.add(
          AttendanceLog(
            memberName: parts[0],
            memberCode: parts[1],
            date: parts[2],
            checkIn: parts[3],
            checkOut: parts[4].isEmpty ? null : parts[4],
            eveningShift: parts[5] == '1',
            latIn: double.tryParse(parts[6]) ?? 0.0,
            lngIn: double.tryParse(parts[7]) ?? 0.0,
            latOut: parts[8].isEmpty ? null : double.tryParse(parts[8]),
            lngOut: parts[9].isEmpty ? null : double.tryParse(parts[9]),
            lateHours: double.tryParse(parts[10]) ?? 0.0,
            earlyLeaveHours: double.tryParse(parts[11]) ?? 0.0,
            overtimeHours: double.tryParse(parts[12]) ?? 0.0,
            nightHours: double.tryParse(parts[13]) ?? 0.0,
          ),
        );
      }
    }

    setState(() {
      if (savedPath != null && savedPath.trim().isNotEmpty) {
        _saveFolderPath = savedPath.trim();
      }
      _team
        ..clear()
        ..addAll(parsedTeam);
      _selectedMemberId = _team.first.id;
      _logs
        ..clear()
        ..addAll(parsedLogs);
    });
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
              e.eveningShift ? '1' : '0',
              e.latIn.toString(),
              e.lngIn.toString(),
              e.latOut?.toString() ?? '',
              e.lngOut?.toString() ?? '',
              e.lateHours.toStringAsFixed(2),
              e.earlyLeaveHours.toStringAsFixed(2),
              e.overtimeHours.toStringAsFixed(2),
              e.nightHours.toStringAsFixed(2),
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
                    'إدارة فريق العمل (إضافة / حذف موظف)',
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
                        ? const Center(child: Text('لا يوجد موظفون في القائمة'))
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
                                  tooltip: 'حذف الموظف',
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
  }

  Future<void> _editStorageLocation() async {
    final controller = TextEditingController(text: _saveFolderPath);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تحديد مكان حفظ ملفات Excel'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'اكتب مسار المجلد على الهاتف:',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'مسار الحفظ',
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                ActionChip(
                  label: const Text('Download'),
                  onPressed: () => controller.text = '/storage/emulated/0/Download/AttendanceReports',
                ),
                ActionChip(
                  label: const Text('Documents'),
                  onPressed: () => controller.text = '/storage/emulated/0/Documents/AttendanceReports',
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('حفظ المسار'),
          ),
        ],
      ),
    );

    if (result != null && result.isNotEmpty) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('save_folder_path', result);
      setState(() {
        _saveFolderPath = result;
        _status = 'تم تحديث مسار الحفظ: $result';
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
        localizedReason: 'تأكيد البصمة أو قفل الجهاز لتسجيل الحضور والانصراف',
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
        ),
      );
    } on PlatformException {
      return false;
    }
  }

  Future<Position?> _getLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return null;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
      ),
    );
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
    required bool eveningShift,
  }) {
    final inDt = _parseTimeOnDate(dateStr, checkInStr);
    if (inDt == null) {
      return {'late': 0.0, 'early': 0.0, 'overtime': 0.0, 'night': 0.0};
    }

    final shiftStart = DateTime(inDt.year, inDt.month, inDt.day, 9, 0);
    final graceEnd = DateTime(inDt.year, inDt.month, inDt.day, 9, 15);
    final shiftEnd = DateTime(inDt.year, inDt.month, inDt.day, 17, 0);

    double lateHours = 0.0;
    if (!eveningShift && inDt.isAfter(graceEnd)) {
      lateHours = inDt.difference(shiftStart).inMinutes / 60.0;
    }

    double earlyLeaveHours = 0.0;
    double overtimeHours = 0.0;
    double nightHours = 0.0;

    final outDtRaw = _parseTimeOnDate(dateStr, checkOutStr);
    if (outDtRaw != null) {
      final outDt = outDtRaw.isBefore(inDt)
          ? outDtRaw.add(const Duration(days: 1))
          : outDtRaw;

      if (!eveningShift && outDt.isBefore(shiftEnd)) {
        earlyLeaveHours = shiftEnd.difference(outDt).inMinutes / 60.0;
      }

      if (eveningShift) {
        final totalHours = outDt.difference(inDt).inMinutes / 60.0;
        nightHours = totalHours;
        if (totalHours > 8.0) {
          overtimeHours = totalHours - 8.0;
        }
      } else {
        if (outDt.isAfter(shiftEnd)) {
          overtimeHours = outDt.difference(shiftEnd).inMinutes / 60.0;
        }
        DateTime cursor = inDt;
        int nightMins = 0;
        while (cursor.isBefore(outDt)) {
          if (cursor.hour >= 21 || cursor.hour < 6) {
            nightMins++;
          }
          cursor = cursor.add(const Duration(minutes: 1));
        }
        nightHours = nightMins / 60.0;
      }
    }

    return {
      'late': _round2(lateHours),
      'early': _round2(earlyLeaveHours),
      'overtime': _round2(overtimeHours),
      'night': _round2(nightHours),
    };
  }

  Future<void> _recordCheckIn() async {
    if (_busy) return;
    final member = _getSelectedMember();
    if (member == null) {
      setState(() => _status = 'أضف موظفًا أولًا من إدارة الفريق');
      return;
    }

    setState(() {
      _busy = true;
      _status = 'جاري التحقق من البصمة...';
    });

    final ok = await _verifyBiometric();
    if (!ok) {
      setState(() {
        _busy = false;
        _status = 'فشل التحقق من الهوية';
      });
      return;
    }

    setState(() => _status = 'جاري التقاط موقع GPS...');
    final pos = await _getLocation();
    if (pos == null) {
      setState(() {
        _busy = false;
        _status = 'تعذر الحصول على الموقع — فعّل GPS واسمح بالتطبيق';
      });
      return;
    }

    final now = DateTime.now();
    final dateStr = _fmtDate(now);
    final timeStr = _fmtTime(now);
    final calc = _calculateHours(
      dateStr: dateStr,
      checkInStr: timeStr,
      eveningShift: _eveningShift,
    );

    final log = AttendanceLog(
      memberName: member.name,
      memberCode: member.code,
      date: dateStr,
      checkIn: timeStr,
      eveningShift: _eveningShift,
      latIn: pos.latitude,
      lngIn: pos.longitude,
      lateHours: calc['late']!,
      earlyLeaveHours: calc['early']!,
      overtimeHours: calc['overtime']!,
      nightHours: calc['night']!,
    );

    setState(() {
      _logs.insert(0, log);
      _busy = false;
      _status = 'تم تسجيل حضور ${member.name} الساعة $timeStr';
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
      setState(() {
        _busy = false;
        _status = 'فشل التحقق من الهوية';
      });
      return;
    }

    setState(() => _status = 'جاري التقاط موقع GPS...');
    final pos = await _getLocation();
    if (pos == null) {
      setState(() {
        _busy = false;
        _status = 'تعذر الحصول على الموقع — فعّل GPS واسمح بالتطبيق';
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
      eveningShift: current.eveningShift,
    );

    final updated = AttendanceLog(
      memberName: current.memberName,
      memberCode: current.memberCode,
      date: current.date,
      checkIn: current.checkIn,
      checkOut: outTimeStr,
      eveningShift: current.eveningShift,
      latIn: current.latIn,
      lngIn: current.lngIn,
      latOut: pos.latitude,
      lngOut: pos.longitude,
      lateHours: calc['late']!,
      earlyLeaveHours: calc['early']!,
      overtimeHours: calc['overtime']!,
      nightHours: calc['night']!,
    );

    setState(() {
      _logs[targetIndex] = updated;
      _busy = false;
      _status = 'تم تسجيل انصراف ${current.memberName} الساعة $outTimeStr';
    });
    await _saveLogs();
  }

  Future<void> _exportExcel() async {
    if (_logs.isEmpty) return;
    final excel = Excel.createExcel();
    final sheet = excel['Attendance'];
    excel.delete('Sheet1');

    sheet.appendRow([
      TextCellValue('Employee Name'),
      TextCellValue('Employee Code'),
      TextCellValue('Date'),
      TextCellValue('Shift'),
      TextCellValue('Check In'),
      TextCellValue('Check Out'),
      TextCellValue('Late (h)'),
      TextCellValue('Early Leave (h)'),
      TextCellValue('Overtime (h)'),
      TextCellValue('Night / Sahrat (h)'),
      TextCellValue('In Lat'),
      TextCellValue('In Lng'),
      TextCellValue('In Maps Link'),
      TextCellValue('Out Lat'),
      TextCellValue('Out Lng'),
      TextCellValue('Out Maps Link'),
    ]);

    for (final r in _logs) {
      final inLink = 'https://maps.google.com/?q=${r.latIn},${r.lngIn}';
      final outLink = (r.latOut != null && r.lngOut != null)
          ? 'https://maps.google.com/?q=${r.latOut},${r.lngOut}'
          : '';
      sheet.appendRow([
        TextCellValue(r.memberName),
        TextCellValue(r.memberCode),
        TextCellValue(r.date),
        TextCellValue(r.eveningShift ? 'Evening / Sahrat' : 'Day (09:00-17:00)'),
        TextCellValue(r.checkIn),
        TextCellValue(r.checkOut ?? ''),
        DoubleCellValue(r.lateHours),
        DoubleCellValue(r.earlyLeaveHours),
        DoubleCellValue(r.overtimeHours),
        DoubleCellValue(r.nightHours),
        DoubleCellValue(r.latIn),
        DoubleCellValue(r.lngIn),
        TextCellValue(inLink),
        r.latOut != null ? DoubleCellValue(r.latOut!) : TextCellValue(''),
        r.lngOut != null ? DoubleCellValue(r.lngOut!) : TextCellValue(''),
        TextCellValue(outLink),
      ]);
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

    setState(() => _status = 'تم حفظ الملف في: $savedPath');

    await Share.shareXFiles(
      [XFile(savedPath)],
      text: 'تقرير الحضور والانصراف (.xlsx)',
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: const Color(0xFFF3F6FB),
      appBar: AppBar(
        title: const Text('سجل الحضور والموقع'),
        centerTitle: true,
        actions: [
          IconButton(
            onPressed: _openTeamManager,
            icon: const Icon(Icons.group_add),
            tooltip: 'إدارة فريق العمل',
          ),
          IconButton(
            onPressed: _editStorageLocation,
            icon: const Icon(Icons.folder_open),
            tooltip: 'تحديد مكان التخزين',
          ),
          IconButton(
            onPressed: _logs.isEmpty ? null : _exportExcel,
            icon: const Icon(Icons.file_download),
            tooltip: 'تصدير Excel',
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
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: _team.any((m) => m.id == _selectedMemberId)
                                ? _selectedMemberId
                                : (_team.isNotEmpty ? _team.first.id : null),
                            decoration: const InputDecoration(
                              labelText: 'اختر الموظف',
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
                        ),
                        const SizedBox(width: 8),
                        IconButton.filledTonal(
                          onPressed: _openTeamManager,
                          icon: const Icon(Icons.person_add),
                          tooltip: 'إضافة / حذف موظف',
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'وردية مسائية / سهرات',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: const Text('الأساسي: 09:00 - 17:00 (سماح حتى 09:15)'),
                      value: _eveningShift,
                      onChanged: (v) => setState(() => _eveningShift = v),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _busy ? null : _recordCheckIn,
                            icon: const Icon(Icons.fingerprint),
                            label: const Text('تسجيل حضور'),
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
                            label: const Text('تسجيل انصراف'),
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
                      child: Text(
                        _status,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    InkWell(
                      onTap: _editStorageLocation,
                      child: Text(
                        'مكان الحفظ: $_saveFolderPath (اضغط للتغيير)',
                        style: TextStyle(fontSize: 11, color: scheme.primary),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: _logs.isEmpty
                  ? const Center(child: Text('لا توجد سجلات حضور حتى الآن'))
                  : ListView.builder(
                      itemCount: _logs.length,
                      itemBuilder: (context, idx) {
                        final item = _logs[idx];
                        return Card(
                          color: Colors.white,
                          elevation: 0,
                          margin: const EdgeInsets.only(bottom: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(color: scheme.outlineVariant),
                          ),
                          child: ListTile(
                            title: Text(
                              '${item.memberName} (${item.memberCode}) — ${item.date}',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              'دخول: ${item.checkIn} | خروج: ${item.checkOut ?? '-'}\n'
                              'تأخير: ${item.lateHours.toStringAsFixed(2)}h | '
                              'مبكر: ${item.earlyLeaveHours.toStringAsFixed(2)}h | '
                              'إضافي: ${item.overtimeHours.toStringAsFixed(2)}h | '
                              'ليلي: ${item.nightHours.toStringAsFixed(2)}h\n'
                              'GPS: ${item.latIn.toStringAsFixed(5)}, ${item.lngIn.toStringAsFixed(5)}',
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
