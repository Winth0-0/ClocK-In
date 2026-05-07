import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  static Future<void> initialize() async {
    try {
      // Initialize timezone data
      tz.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Asia/Bangkok'));

      const AndroidInitializationSettings androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');

      const DarwinInitializationSettings iosSettings =
          DarwinInitializationSettings(
            requestSoundPermission: true,
            requestBadgePermission: true,
            requestAlertPermission: true,
          );

      const InitializationSettings initSettings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );

      await _notifications.initialize(initSettings);
      await requestPermissions();
    } catch (e) {
      print('Failed to initialize notifications: $e');
      // Don't throw error, just log it
    }
  }

  static Future<bool> requestPermissions() async {
    try {
      // Check and request notification permissions
      final androidPlugin = _notifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();

      if (androidPlugin != null) {
        // Request notification permission
        final notificationGranted = await androidPlugin.requestNotificationsPermission();
        print('Notification permission granted: $notificationGranted');

        // Request exact alarm permission
        final exactAlarmGranted = await androidPlugin.requestExactAlarmsPermission();
        print('Exact alarm permission granted: $exactAlarmGranted');

        return notificationGranted == true;
      }

      // For iOS
      final iosPlugin = _notifications
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      
      if (iosPlugin != null) {
        final result = await iosPlugin.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return result == true;
      }

      return false;
    } catch (e) {
      print('Error requesting permissions: $e');
      return false;
    }
  }

  static Future<void> scheduleWorkReminders() async {
    // Cancel existing notifications
    await _notifications.cancelAll();

    // Schedule daily notifications for Monday to Friday
    for (int day = 1; day <= 5; day++) {
      // Morning notification (8:00 AM)
      await _scheduleWeeklyNotification(
        id: day * 10 + 1,
        title: '⏰ เวลาเข้างาน',
        body: 'อย่าลืมลงเวลาเข้างาน! 📝',
        weekday: day,
        hour: 8,
        minute: 0,
      );

      // Evening notification (5:30 PM)
      await _scheduleWeeklyNotification(
        id: day * 10 + 2,
        title: '🏠 เวลาออกงาน',
        body: 'อย่าลืมลงเวลาออกงาน! 📝',
        weekday: day,
        hour: 17,
        minute: 30,
      );
    }
  }

  static Future<void> _scheduleWeeklyNotification({
    required int id,
    required String title,
    required String body,
    required int weekday,
    required int hour,
    required int minute,
  }) async {
    await _notifications.zonedSchedule(
      id,
      title,
      body,
      _nextInstanceOfWeekday(weekday, hour, minute),
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'work_reminders',
          'Work Reminders',
          channelDescription: 'Notifications for work time reminders',
          importance: Importance.high,
          priority: Priority.high,
          showWhen: true,
          icon: '@mipmap/ic_launcher',
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  static tz.TZDateTime _nextInstanceOfWeekday(
    int weekday,
    int hour,
    int minute,
  ) {
    tz.TZDateTime scheduledDate = tz.TZDateTime.now(tz.local);
    scheduledDate = tz.TZDateTime(
      tz.local,
      scheduledDate.year,
      scheduledDate.month,
      scheduledDate.day,
      hour,
      minute,
    );

    // Find the next occurrence of the specified weekday
    while (scheduledDate.weekday != weekday) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }

    // If the time has already passed today, schedule for next week
    if (scheduledDate.isBefore(tz.TZDateTime.now(tz.local))) {
      scheduledDate = scheduledDate.add(const Duration(days: 7));
    }

    return scheduledDate;
  }

  static Future<void> cancelAllNotifications() async {
    await _notifications.cancelAll();
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize notifications with error handling
  try {
    await NotificationService.initialize();
  } catch (e) {
    print('Notification initialization failed: $e');
    // Continue without notifications if initialization fails
  }
  
  runApp(const ClockInApp());
}

class ClockInApp extends StatelessWidget {
  const ClockInApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ClockIN App',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFF46F22),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF46F22),
          foregroundColor: Colors.white,
          elevation: 0,
        ),
      ),
      home: const SplashScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _checkUserCode();
  }

  _checkUserCode() async {
    await Future.delayed(const Duration(seconds: 2));
    final prefs = await SharedPreferences.getInstance();
    final userCode = prefs.getString('user_code');

    if (mounted) {
      if (userCode != null && userCode.isNotEmpty) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => const PinVerificationScreen(),
          ),
        );
      } else {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const CodeSetupScreen()),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF46F22),
      body: const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.access_time_rounded, size: 80, color: Colors.white),
            SizedBox(height: 20),
            Text(
              'ClockIN',
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            SizedBox(height: 10),
            Text(
              'ระบบลงเวลาทำงาน',
              style: TextStyle(fontSize: 16, color: Colors.white70),
            ),
            SizedBox(height: 40),
            CircularProgressIndicator(color: Colors.white),
          ],
        ),
      ),
    );
  }
}

class CodeSetupScreen extends StatefulWidget {
  const CodeSetupScreen({super.key});

  @override
  State<CodeSetupScreen> createState() => _CodeSetupScreenState();
}

class _CodeSetupScreenState extends State<CodeSetupScreen>
    with TickerProviderStateMixin {
  List<String> _code = ['', '', '', ''];
  List<String> _pin = ['', '', '', ''];
  List<FocusNode> _codeFocusNodes = [];
  List<FocusNode> _pinFocusNodes = [];
  late AnimationController _animationController;
  late AnimationController _pulseController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _pulseAnimation;
  bool _isLoading = false;
  bool _isCodeComplete = false;
  bool _isPinComplete = false;

  @override
  void initState() {
    super.initState();

    // Initialize focus nodes
    for (int i = 0; i < 4; i++) {
      _codeFocusNodes.add(FocusNode());
      _pinFocusNodes.add(FocusNode());
    }

    // Initialize animations
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _animationController.forward();
    _pulseController.repeat(reverse: true);
  }

  @override
  void dispose() {
    for (var node in _codeFocusNodes) {
      node.dispose();
    }
    for (var node in _pinFocusNodes) {
      node.dispose();
    }
    _animationController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  void _onCodeChanged(String value, int index) {
    setState(() {
      _code[index] = value;
      _isCodeComplete = _code.every((digit) => digit.isNotEmpty);
    });

    if (value.isNotEmpty && index < 3) {
      _codeFocusNodes[index + 1].requestFocus();
    } else if (value.isEmpty && index > 0) {
      _codeFocusNodes[index - 1].requestFocus();
    }

    if (_isCodeComplete && !_isPinComplete) {
      _pinFocusNodes[0].requestFocus();
    }
  }

  void _onPinChanged(String value, int index) {
    setState(() {
      _pin[index] = value;
      _isPinComplete = _pin.every((digit) => digit.isNotEmpty);
    });

    if (value.isNotEmpty && index < 3) {
      _pinFocusNodes[index + 1].requestFocus();
    } else if (value.isEmpty && index > 0) {
      _pinFocusNodes[index - 1].requestFocus();
    }

    // Auto-save when both CODE and PIN are complete
    if (_isCodeComplete && _isPinComplete && !_isLoading) {
      Future.delayed(const Duration(milliseconds: 500), () {
        if (_isCodeComplete && _isPinComplete && !_isLoading) {
          _saveCodeAndPin();
        }
      });
    }
  }

  _saveCodeAndPin() async {
    String codeString = _code.join();
    String pinString = _pin.join();

    if (codeString.length != 4 || pinString.length != 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('กรุณากรอก CODE และ PIN ให้ครบ 4 หลัก'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_code', codeString);
    await prefs.setString('user_pin', pinString);

    await Future.delayed(const Duration(milliseconds: 1000));

    if (mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const MainScreen()),
      );
    }

    setState(() {
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF46F22), Color(0xFFE55A1C), Color(0xFFD54E14)],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 40),

                  // Header Section
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(25),
                      border: Border.all(
                        color: Colors.white.withOpacity(0.3),
                        width: 1,
                      ),
                    ),
                    child: Column(
                      children: [
                        ScaleTransition(
                          scale: _pulseAnimation,
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.2),
                                  blurRadius: 20,
                                  offset: const Offset(0, 10),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.access_time_rounded,
                              size: 60,
                              color: Color(0xFFF46F22),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        const Text(
                          'CLOCK IN',
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),

                  const SizedBox(height: 40),

                  // CODE Section
                  _buildSectionCard(
                    title: 'CODE 4 หลัก',
                    subtitle: 'สร้างรหัสสำหรับแสดงตัวตน',
                    icon: Icons.qr_code_2,
                    isCode: true,
                  ),

                  const SizedBox(height: 30),

                  // PIN Section
                  _buildSectionCard(
                    title: 'PIN 4 หลัก',
                    subtitle: 'สร้างรหัสผ่านสำหรับเข้าสู่ระบบ',
                    icon: Icons.lock_rounded,
                    isCode: false,
                  ),

                  const SizedBox(height: 50),

                  // Status Indicator
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    height: 65,
                    decoration: BoxDecoration(
                      gradient: _isLoading
                          ? const LinearGradient(
                              colors: [Color(0xFF2196F3), Color(0xFF1976D2)],
                            )
                          : _isCodeComplete && _isPinComplete
                          ? const LinearGradient(
                              colors: [Color(0xFF4CAF50), Color(0xFF45A049)],
                            )
                          : LinearGradient(
                              colors: [
                                Colors.white.withOpacity(0.3),
                                Colors.white.withOpacity(0.2),
                              ],
                            ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow:
                          (_isCodeComplete && _isPinComplete) || _isLoading
                          ? [
                              BoxShadow(
                                color: _isLoading
                                    ? const Color(0xFF2196F3).withOpacity(0.4)
                                    : const Color(0xFF4CAF50).withOpacity(0.4),
                                blurRadius: 15,
                                offset: const Offset(0, 8),
                              ),
                            ]
                          : [],
                    ),
                    child: Center(
                      child: _isLoading
                          ? Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const SizedBox(
                                  height: 30,
                                  width: 30,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 3,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                const Text(
                                  'กำลังบันทึกข้อมูล...',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  _isCodeComplete && _isPinComplete
                                      ? Icons.check_circle_rounded
                                      : Icons.edit_rounded,
                                  color: Colors.white,
                                  size: 24,
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  _isCodeComplete && _isPinComplete
                                      ? 'ข้อมูลครบถ้วน กำลังเข้าสู่ระบบ...'
                                      : 'กรุณากรอกข้อมูล ให้ครบถ้วน',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),

                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isCode,
  }) {
    final List<String> digits = isCode ? _code : _pin;
    final List<FocusNode> focusNodes = isCode
        ? _codeFocusNodes
        : _pinFocusNodes;
    final bool isComplete = isCode ? _isCodeComplete : _isPinComplete;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(25),
        border: isComplete
            ? Border.all(color: const Color(0xFF4CAF50), width: 4)
            : null,
        boxShadow: [
          BoxShadow(
            color: isComplete
                ? const Color(0xFF4CAF50).withOpacity(0.2)
                : Colors.black.withOpacity(0.1),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isComplete
                      ? const Color(0xFF4CAF50).withOpacity(0.1)
                      : const Color(0xFFF46F22).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  icon,
                  color: isComplete
                      ? const Color(0xFF4CAF50)
                      : const Color(0xFFF46F22),
                  size: 28,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF333333),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: List.generate(4, (index) {
              return _buildDigitInput(
                index: index,
                value: digits[index],
                focusNode: focusNodes[index],
                isCode: isCode,
                isObscure: !isCode,
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildDigitInput({
    required int index,
    required String value,
    required FocusNode focusNode,
    required bool isCode,
    required bool isObscure,
  }) {
    return Container(
      width: 60,
      height: 70,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: value.isNotEmpty
              ? const Color(0xFFF46F22)
              : Colors.grey.withOpacity(0.3),
          width: 2,
        ),
        color: value.isNotEmpty
            ? const Color(0xFFF46F22).withOpacity(0.05)
            : Colors.grey.withOpacity(0.05),
        boxShadow: value.isNotEmpty
            ? [
                BoxShadow(
                  color: const Color(0xFFF46F22).withOpacity(0.2),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ]
            : [],
      ),
      child: TextField(
        focusNode: focusNode,
        textAlign: TextAlign.center,
        textAlignVertical: TextAlignVertical.center,
        style: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.bold,
          color: value.isNotEmpty ? const Color(0xFFF46F22) : Colors.grey[600],
          height: 1.2,
        ),
        keyboardType: TextInputType.number,
        maxLength: 1,
        obscureText: isObscure && value.isNotEmpty,
        decoration: const InputDecoration(
          border: InputBorder.none,
          counterText: '',
          contentPadding: EdgeInsets.symmetric(vertical: 20),
          isDense: true,
        ),
        onChanged: (newValue) {
          if (newValue.isNotEmpty && RegExp(r'^[0-9]$').hasMatch(newValue)) {
            if (isCode) {
              _onCodeChanged(newValue, index);
            } else {
              _onPinChanged(newValue, index);
            }
          } else if (newValue.isEmpty) {
            if (isCode) {
              _onCodeChanged('', index);
            } else {
              _onPinChanged('', index);
            }
          }
        },
        onTap: () {
          // Clear field when tapped for easier editing
          if (isCode) {
            setState(() {
              _code[index] = '';
            });
          } else {
            setState(() {
              _pin[index] = '';
            });
          }
        },
      ),
    );
  }
}

class PinVerificationScreen extends StatefulWidget {
  const PinVerificationScreen({super.key});

  @override
  State<PinVerificationScreen> createState() => _PinVerificationScreenState();
}

class _PinVerificationScreenState extends State<PinVerificationScreen> {
  String _pin = '';
  bool _isLoading = false;

  void _addDigit(String digit) {
    if (_pin.length < 4) {
      setState(() {
        _pin += digit;
      });

      // Auto verify when 4 digits entered
      if (_pin.length == 4) {
        _verifyPin();
      }
    }
  }

  void _removeDigit() {
    if (_pin.isNotEmpty) {
      setState(() {
        _pin = _pin.substring(0, _pin.length - 1);
      });
    }
  }

  Future<void> _verifyPin() async {
    if (_pin.length != 4) return;

    setState(() {
      _isLoading = true;
    });

    final prefs = await SharedPreferences.getInstance();
    final savedPin = prefs.getString('user_pin');

    await Future.delayed(const Duration(milliseconds: 500));

    if (savedPin == _pin) {
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const MainScreen()),
        );
      }
    } else {
      setState(() {
        _pin = '';
        _isLoading = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('PIN ไม่ถูกต้อง กรุณาลองใหม่'),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 2),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFF46F22), Color(0xFFE55A1C)],
          ),
        ),
        child: Stack(
          children: [
            SafeArea(
              child: Column(
                children: [
                  // Header Section
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.access_time_rounded,
                          size: 40,
                          color: Colors.white,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'ป้อน PIN เพื่อเข้าสู่ระบบ',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'กรุณาป้อน PIN 4 หลัก',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.white.withOpacity(0.8),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // PIN Dots Section
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(4, (index) {
                        return Container(
                          margin: const EdgeInsets.symmetric(horizontal: 10),
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: index < _pin.length
                                ? Colors.white
                                : Colors.white.withOpacity(0.3),
                            shape: BoxShape.circle,
                            boxShadow: index < _pin.length
                                ? [
                                    BoxShadow(
                                      color: Colors.white.withOpacity(0.3),
                                      blurRadius: 6,
                                      spreadRadius: 1,
                                    ),
                                  ]
                                : null,
                          ),
                        );
                      }),
                    ),
                  ),

                  // Numpad Section
                  Container(
                    height: 400, // Fixed height to prevent shrinking
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.95),
                      borderRadius: BorderRadius.circular(25),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.1),
                          blurRadius: 15,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 25,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              _buildNumberButton('1'),
                              _buildNumberButton('2'),
                              _buildNumberButton('3'),
                            ],
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              _buildNumberButton('4'),
                              _buildNumberButton('5'),
                              _buildNumberButton('6'),
                            ],
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              _buildNumberButton('7'),
                              _buildNumberButton('8'),
                              _buildNumberButton('9'),
                            ],
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              Container(width: 70, height: 70), // Placeholder
                              _buildNumberButton('0'),
                              _buildDeleteButton(),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 10),

                  // Time Section
                  Container(
                    margin: const EdgeInsets.fromLTRB(0, 0, 0, 20),
                    width: double.infinity,
                    constraints: const BoxConstraints(maxWidth: 450),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 40,
                      vertical: 30,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(25),
                      border: Border.all(
                        color: Colors.white.withOpacity(0.3),
                        width: 1,
                      ),
                    ),
                    child: StreamBuilder(
                      stream: Stream.periodic(const Duration(seconds: 1)),
                      builder: (context, snapshot) {
                        final now = DateTime.now();
                        final timeStr =
                            '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
                        final dateStr =
                            '${now.day} ${_getThaiMonth(now.month)} ${now.year + 543}';

                        return Column(
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                timeStr,
                                style: const TextStyle(
                                  fontSize: 46,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                  letterSpacing: 4,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                dateStr,
                                style: const TextStyle(
                                  fontSize: 20,
                                  color: Colors.white70,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),

            // Loading overlay
            if (_isLoading)
              Positioned(
                bottom: 30,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.7),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: const CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 3,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildNumberButton(String number) {
    return Container(
      width: 70,
      height: 70,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFF46F22).withOpacity(0.25),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(
          color: const Color(0xFFF46F22).withOpacity(0.15),
          width: 1.5,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(35),
          onTap: _isLoading ? null : () => _addDigit(number),
          splashColor: const Color(0xFFF46F22).withOpacity(0.2),
          highlightColor: const Color(0xFFF46F22).withOpacity(0.1),
          child: Center(
            child: Text(
              number,
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: Color(0xFFF46F22),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDeleteButton() {
    return Container(
      width: 70,
      height: 70,
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.3),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(color: Colors.grey.withOpacity(0.2), width: 1.5),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(35),
          onTap: _isLoading ? null : _removeDigit,
          splashColor: Colors.grey.withOpacity(0.2),
          highlightColor: Colors.grey.withOpacity(0.1),
          child: const Center(
            child: Icon(Icons.backspace_outlined, size: 26, color: Colors.grey),
          ),
        ),
      ),
    );
  }

  String _getThaiMonth(int month) {
    const months = [
      '',
      'มกราคม',
      'กุมภาพันธ์',
      'มีนาคม',
      'เมษายน',
      'พฤษภาคม',
      'มิถุนายน',
      'กรกฎาคม',
      'สิงหาคม',
      'กันยายน',
      'ตุลาคม',
      'พฤศจิกายน',
      'ธันวาคม',
    ];
    return months[month];
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  String _userCode = '';
  List<Map<String, String>> _timeRecords = [];
  String _userName = '';
  bool _isLoadingAPI = false;
  int _selectedYear = DateTime.now().year;
  int _selectedMonth = DateTime.now().month;

  @override
  void initState() {
    super.initState();
    _loadUserCode();
    _loadTimeRecords();
    _setupNotifications();
  }

  Future<void> _setupNotifications() async {
    try {
      // Check and request permissions first
      final hasPermission = await NotificationService.requestPermissions();
      
      if (!hasPermission) {
        if (mounted) {
          _showPermissionDialog();
        }
        return;
      }

      // Schedule work reminders when the app starts
      await NotificationService.scheduleWorkReminders();
    } catch (e) {
      print('Failed to setup notifications: $e');
      // Continue without notifications if setup fails
    }
  }

  void _showPermissionDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.notifications_off_outlined,
                  color: Colors.orange,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'อนุญาตการแจ้งเตือน',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF333333),
                  ),
                ),
              ),
            ],
          ),
          content: const Text(
            'แอปต้องการสิทธิ์ในการส่งการแจ้งเตือนเพื่อเตือนคุณในเวลาทำงาน (8:00 และ 17:30)',
            style: TextStyle(
              fontSize: 16,
              height: 1.4,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('ข้าม'),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.of(context).pop();
                final hasPermission = await NotificationService.requestPermissions();
                if (hasPermission) {
                  await NotificationService.scheduleWorkReminders();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('เปิดการแจ้งเตือนสำเร็จ'),
                        backgroundColor: Colors.green,
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF46F22),
                foregroundColor: Colors.white,
              ),
              child: const Text('อนุญาต'),
            ),
          ],
        );
      },
    );
  }

  _loadUserCode() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString('user_code') ?? '';
    setState(() {
      _userCode = code;
    });

    // เรียก API หลังจากโหลด user code
    if (code.isNotEmpty) {
      await _fetchTimeRecordsFromAPI();
    }
  }

  Future<void> _fetchTimeRecordsFromAPI() async {
    setState(() {
      _isLoadingAPI = true;
    });

    try {
      final url =
          'https://api.drugnetcenter.com/User/TimeInOut/$_userCode/$_selectedYear/$_selectedMonth';

      print('Fetching data from: $url'); // Debug log

      final response = await http
          .get(
            Uri.parse(url),
            headers: {
              'Content-Type': 'application/json',
              'User-Agent': 'ClockIN App',
            },
          )
          .timeout(
            const Duration(seconds: 30), // Add timeout
            onTimeout: () {
              throw Exception(
                'Connection timeout - กรุณาตรวจสอบการเชื่อมต่ออินเทอร์เน็ต',
              );
            },
          );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        setState(() {
          _userName = data['name'] ?? '';
        });

        // แปลงข้อมูลจาก API เป็นรูปแบบที่ app ใช้
        List<Map<String, String>> apiRecords = [];

        if (data['time'] != null) {
          for (var record in data['time']) {
            final dateTime = DateTime.parse(record['dateStamp']);
            final dateStr =
                '${dateTime.day}/${dateTime.month}/${dateTime.year + 543}';

            apiRecords.add({
              'date': dateStr,
              'timeIn': record['inTime'] ?? '',
              'timeOut': record['outTime'] ?? '',
            });
          }
        }

        // รวมข้อมูลจาก API กับข้อมูลท้องถิ่น (เฉพาะเดือนปัจจุบัน)
        if (_selectedYear == DateTime.now().year &&
            _selectedMonth == DateTime.now().month) {
          _mergeTimeRecords(apiRecords);
        } else {
          // ถ้าเป็นเดือนอื่น แสดงเฉพาะข้อมูลจาก API
          setState(() {
            _timeRecords = apiRecords;
            _timeRecords.sort((a, b) {
              final dateA = _parseThaiDate(a['date']!);
              final dateB = _parseThaiDate(b['date']!);
              return dateB.compareTo(dateA);
            });
          });
        }
      } else {
        if (mounted) {
          String errorMessage = 'ไม่สามารถดึงข้อมูลได้';

          switch (response.statusCode) {
            case 400:
              errorMessage = 'ข้อมูลที่ส่งไม่ถูกต้อง (400)';
              break;
            case 401:
              errorMessage = 'ไม่มีสิทธิ์เข้าถึง กรุณาตรวจสอบ CODE (401)';
              break;
            case 404:
              errorMessage = 'ไม่พบข้อมูลผู้ใช้ กรุณาตรวจสอบ CODE (404)';
              break;
            case 417:
              errorMessage =
                  'เซิร์ฟเวอร์ไม่สามารถประมวลผลได้ กรุณาลองใหม่ (417)';
              break;
            case 500:
              errorMessage = 'เกิดข้อผิดพลาดที่เซิร์ฟเวอร์ (500)';
              break;
            default:
              errorMessage = 'ไม่สามารถดึงข้อมูลได้: ${response.statusCode}';
          }

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(errorMessage),
              backgroundColor: response.statusCode == 417
                  ? Colors.red
                  : Colors.orange,
              behavior: SnackBarBehavior.floating,
              action: SnackBarAction(
                label: 'ลองใหม่',
                textColor: Colors.white,
                onPressed: _fetchTimeRecordsFromAPI,
              ),
            ),
          );
        }
      }
    } on http.ClientException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'ไม่สามารถเชื่อมต่อได้: กรุณาตรวจสอบการเชื่อมต่ออินเทอร์เน็ต',
            ),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
            action: SnackBarAction(
              label: 'ลองใหม่',
              textColor: Colors.white,
              onPressed: _fetchTimeRecordsFromAPI,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        String errorMessage = 'เกิดข้อผิดพลาด: ';
        if (e.toString().contains('SocketException') ||
            e.toString().contains('Failed host lookup')) {
          errorMessage =
              'ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์ได้ กรุณาตรวจสอบ:\n• การเชื่อมต่ออินเทอร์เน็ต\n• การตั้งค่า Network/Firewall';
        } else if (e.toString().contains('timeout')) {
          errorMessage = 'การเชื่อมต่อหมดเวลา กรุณาลองใหม่อีกครั้ง';
        } else {
          errorMessage += e.toString();
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 5),
            action: SnackBarAction(
              label: 'ลองใหม่',
              textColor: Colors.white,
              onPressed: _fetchTimeRecordsFromAPI,
            ),
          ),
        );
      }
    } finally {
      setState(() {
        _isLoadingAPI = false;
      });
    }
  }

  void _mergeTimeRecords(List<Map<String, String>> apiRecords) {
    // สร้าง Map สำหรับเก็บข้อมูลแยกตามวันที่
    Map<String, Map<String, String>> mergedData = {};

    // เพิ่มข้อมูลจาก API
    for (var record in apiRecords) {
      mergedData[record['date']!] = record;
    }

    // เพิ่มข้อมูลท้องถิ่นที่ไม่ซ้ำกับ API
    for (var record in _timeRecords) {
      if (!mergedData.containsKey(record['date'])) {
        mergedData[record['date']!] = record;
      }
    }

    // แปลงกลับเป็น List และเรียงตามวันที่
    setState(() {
      _timeRecords = mergedData.values.toList();
      _timeRecords.sort((a, b) {
        // เรียงจากใหม่ไปเก่า (ปัจจุบันไปอดีต)
        final dateA = _parseThaiDate(a['date']!);
        final dateB = _parseThaiDate(b['date']!);
        return dateB.compareTo(dateA);
      });
    });
  }

  DateTime _parseThaiDate(String thaiDate) {
    final parts = thaiDate.split('/');
    final day = int.parse(parts[0]);
    final month = int.parse(parts[1]);
    final year = int.parse(parts[2]) - 543; // แปลงจากปี พ.ศ. เป็น ค.ศ.
    return DateTime(year, month, day);
  }

  bool _isIncompleteRecord(Map<String, String> record) {
    final now = DateTime.now();
    final todayStr = '${now.day}/${now.month}/${now.year + 543}';

    // ถ้าเป็นวันปัจจุบัน ไม่ต้องไฮไลท์แดง (เพราะยังอาจลงเวลาไม่เสร็จ)
    if (record['date'] == todayStr) {
      return false;
    }

    // ตรวจสอบว่าลงเวลาไม่ครบหรือไม่ (สำหรับวันอื่นๆ ทั้งเดือนปัจจุบันและเดือนอื่น)
    final hasTimeIn = record['timeIn']!.isNotEmpty;
    final hasTimeOut = record['timeOut']!.isNotEmpty;

    return !hasTimeIn || !hasTimeOut;
  }

  void _showMonthYearPicker() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        int tempYear = _selectedYear;
        int tempMonth = _selectedMonth;

        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF46F22).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.calendar_month,
                      color: Color(0xFFF46F22),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'เลือกเดือน/ปี',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF333333),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Year Selector
                  Row(
                    children: [
                      const Text('ปี: ', style: TextStyle(fontSize: 16)),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: tempYear,
                          decoration: InputDecoration(
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                          ),
                          items: List.generate(5, (index) {
                            final year = DateTime.now().year - 2 + index;
                            return DropdownMenuItem(
                              value: year,
                              child: Text('${year + 543}'),
                            );
                          }),
                          onChanged: (value) {
                            setDialogState(() {
                              tempYear = value!;
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // Month Selector
                  Row(
                    children: [
                      const Text('เดือน: ', style: TextStyle(fontSize: 16)),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: tempMonth,
                          decoration: InputDecoration(
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                          ),
                          items: List.generate(12, (index) {
                            final month = index + 1;
                            return DropdownMenuItem(
                              value: month,
                              child: Text(_getThaiMonth(month)),
                            );
                          }),
                          onChanged: (value) {
                            setDialogState(() {
                              tempMonth = value!;
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'ยกเลิก',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey[600],
                    ),
                  ),
                ),
                ElevatedButton(
                  onPressed: () {
                    setState(() {
                      _selectedYear = tempYear;
                      _selectedMonth = tempMonth;
                    });
                    Navigator.of(context).pop();
                    _fetchTimeRecordsFromAPI();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFF46F22),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  child: const Text(
                    'ดูข้อมูล',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  _loadTimeRecords() async {
    final prefs = await SharedPreferences.getInstance();
    final records = prefs.getStringList('time_records') ?? [];
    setState(() {
      _timeRecords = records.map((record) {
        final parts = record.split('|');
        return {
          'date': parts[0],
          'timeIn': parts.length > 1 ? parts[1] : '',
          'timeOut': parts.length > 2 ? parts[2] : '',
        };
      }).toList();

      // เรียงลำดับจากปัจจุบันไปอดีต
      _timeRecords.sort((a, b) {
        final dateA = _parseThaiDate(a['date']!);
        final dateB = _parseThaiDate(b['date']!);
        return dateB.compareTo(dateA);
      });
    });
  }

  _clockIn() {
    final now = DateTime.now();
    final dateStr = '${now.day}/${now.month}/${now.year + 543}';
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    // Find today's record
    final todayRecord = _timeRecords.firstWhere(
      (record) => record['date'] == dateStr,
      orElse: () => {'date': dateStr, 'timeIn': '', 'timeOut': ''},
    );

    if (todayRecord['timeIn']!.isEmpty) {
      // Confirm clock in
      _showConfirmDialog(
        title: 'ยืนยันการลงเวลาเข้างาน',
        message: 'คุณต้องการลงเวลาเข้างานเวลา $timeStr หรือไม่?',
        onConfirm: () async {
          await _sendTimeToAPI();
        },
      );
    } else if (todayRecord['timeOut']!.isEmpty) {
      // Confirm clock out
      _showConfirmDialog(
        title: 'ยืนยันการลงเวลาออกงาน',
        message: 'คุณต้องการลงเวลาออกงานเวลา $timeStr หรือไม่?',
        onConfirm: () async {
          await _sendTimeToAPI();
        },
      );
    } else {
      // Already clocked in and out
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('วันนี้ลงเวลาครบแล้ว'),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _sendTimeToAPI() async {
    try {
      // แสดง loading
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
              SizedBox(width: 16),
              Text('กำลังลงเวลา...'),
            ],
          ),
          backgroundColor: Colors.blue,
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 30),
        ),
      );

      final url = 'https://api.drugnetcenter.com/User/SetTimeInOut/$_userCode';

      print('Sending time to: $url'); // Debug log

      final response = await http
          .post(
            Uri.parse(url),
            headers: {
              'Content-Type': 'application/json',
              'User-Agent': 'ClockIN App',
            },
          )
          .timeout(
            const Duration(seconds: 30), // Add timeout
            onTimeout: () {
              throw Exception(
                'Connection timeout - กรุณาตรวจสอบการเชื่อมต่ออินเทอร์เน็ต',
              );
            },
          );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        // ซ่อน loading snackbar
        ScaffoldMessenger.of(context).hideCurrentSnackBar();

        // ตรวจสอบ success status
        bool isSuccess = false;
        String message = 'ไม่ทราบสถานะ';

        // ตรวจสอบรูปแบบของ response
        if (data is Map<String, dynamic>) {
          isSuccess = data['success'] == true;
          message =
              data['message'] ??
              (isSuccess ? 'ลงเวลาสำเร็จ' : 'ลงเวลาไม่สำเร็จ');
        } else if (data is bool) {
          // กรณี response เป็น boolean true/false โดยตรง
          isSuccess = data;
          message = isSuccess ? 'ลงเวลาสำเร็จ' : 'ลงเวลาไม่สำเร็จ';
        } else if (data is List && data.isEmpty) {
          // กรณี response เป็น array ว่าง []
          isSuccess = false;
          message = 'ไม่ได้รับข้อมูลจากเซิร์ฟเวอร์';
        } else {
          // กรณี response เป็นรูปแบบอื่นๆ
          isSuccess = false;
          message = 'รูปแบบข้อมูลจากเซิร์ฟเวอร์ไม่ถูกต้อง';
        }

        // แสดงผลลัพธ์
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: isSuccess ? Colors.green : Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );

        // เรียกข้อมูลใหม่จาก API เฉพาะเมื่อ success = true
        if (isSuccess) {
          await _fetchTimeRecordsFromAPI();
        }
      } else {
        // ซ่อน loading snackbar
        ScaffoldMessenger.of(context).hideCurrentSnackBar();

        String errorMessage = 'ไม่สามารถลงเวลาได้';

        switch (response.statusCode) {
          case 400:
            errorMessage = 'ข้อมูลที่ส่งไม่ถูกต้อง (400)';
            break;
          case 401:
            errorMessage = 'ไม่มีสิทธิ์ลงเวลา กรุณาตรวจสอบ CODE (401)';
            break;
          case 404:
            errorMessage = 'ไม่พบข้อมูลผู้ใช้ กรุณาตรวจสอบ CODE (404)';
            break;
          case 417:
            errorMessage = 'เซิร์ฟเวอร์ไม่สามารถประมวลผลได้ กรุณาลองใหม่ (417)';
            break;
          case 500:
            errorMessage = 'เกิดข้อผิดพลาดที่เซิร์ฟเวอร์ (500)';
            break;
          default:
            errorMessage = 'ไม่สามารถลงเวลาได้: ${response.statusCode}';
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
            action: SnackBarAction(
              label: 'ลองใหม่',
              textColor: Colors.white,
              onPressed: _sendTimeToAPI,
            ),
          ),
        );
      }
    } on http.ClientException {
      // ซ่อน loading snackbar
      ScaffoldMessenger.of(context).hideCurrentSnackBar();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'ไม่สามารถเชื่อมต่อได้: กรุณาตรวจสอบการเชื่อมต่ออินเทอร์เน็ต',
          ),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'ลองใหม่',
            textColor: Colors.white,
            onPressed: _sendTimeToAPI,
          ),
        ),
      );
    } catch (e) {
      // ซ่อน loading snackbar
      ScaffoldMessenger.of(context).hideCurrentSnackBar();

      String errorMessage = 'เกิดข้อผิดพลาด: ';
      if (e.toString().contains('SocketException') ||
          e.toString().contains('Failed host lookup')) {
        errorMessage =
            'ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์ได้ กรุณาตรวจสอบ:\n• การเชื่อมต่ออินเทอร์เน็ต\n• การตั้งค่า Network/Firewall';
      } else if (e.toString().contains('timeout')) {
        errorMessage = 'การเชื่อมต่อหมดเวลา กรุณาลองใหม่อีกครั้ง';
      } else {
        errorMessage += e.toString();
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 5),
          action: SnackBarAction(
            label: 'ลองใหม่',
            textColor: Colors.white,
            onPressed: _sendTimeToAPI,
          ),
        ),
      );
    }
  }

  void _showNotificationSettings() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF46F22).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.notifications_outlined,
                  color: Color(0xFFF46F22),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'การแจ้งเตือน',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF333333),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'แจ้งเตือนลงเวลาทำงาน (จันทร์-ศุกร์)',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF333333),
                ),
              ),
              const SizedBox(height: 16),
              _buildNotificationItem(
                icon: Icons.login_rounded,
                title: '🌅 เวลาเข้างาน',
                time: '08:00 น.',
                color: const Color(0xFF4CAF50),
              ),
              const SizedBox(height: 12),
              _buildNotificationItem(
                icon: Icons.logout_rounded,
                title: '🌆 เวลาออกงาน',
                time: '17:30 น.',
                color: const Color(0xFF2196F3),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.blue[700], size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'การแจ้งเตือนจะทำงานแม้ปิดแอปแล้ว',
                        style: TextStyle(fontSize: 12, color: Colors.blue[700]),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await NotificationService.cancelAllNotifications();
                if (context.mounted) {
                  Navigator.of(context).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('ปิดการแจ้งเตือนแล้ว'),
                      backgroundColor: Colors.orange,
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              },
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                'ปิดการแจ้งเตือน',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey[600],
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () async {
                await NotificationService.scheduleWorkReminders();
                if (context.mounted) {
                  Navigator.of(context).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('เปิดการแจ้งเตือนแล้ว'),
                      backgroundColor: Colors.green,
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF46F22),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
              child: const Text(
                'เปิดการแจ้งเตือน',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildNotificationItem({
    required IconData icon,
    required String title,
    required String time,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3), width: 1),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withOpacity(0.2),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
                Text(
                  time,
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  _showConfirmDialog({
    required String title,
    required String message,
    required VoidCallback onConfirm,
  }) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF46F22).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.access_time_rounded,
                  color: Color(0xFFF46F22),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF333333),
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            message,
            style: TextStyle(
              fontSize: 16,
              color: Colors.grey[700],
              height: 1.4,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                'ยกเลิก',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey[600],
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop();
                onConfirm();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF46F22),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
              child: const Text(
                'ยืนยัน',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
  }

  String _getThaiMonth(int month) {
    const months = [
      '',
      'มกราคม',
      'กุมภาพันธ์',
      'มีนาคม',
      'เมษายน',
      'พฤษภาคม',
      'มิถุนายน',
      'กรกฎาคม',
      'สิงหาคม',
      'กันยายน',
      'ตุลาคม',
      'พฤศจิกายน',
      'ธันวาคม',
    ];
    return months[month];
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final dateStr = '${now.day}/${now.month}/${now.year + 543}';
    final todayRecord = _timeRecords.firstWhere(
      (record) => record['date'] == dateStr,
      orElse: () => {'date': dateStr, 'timeIn': '', 'timeOut': ''},
    );

    // ตรวจสอบว่ากำลังดูเดือนปัจจุบันหรือไม่
    final isCurrentMonth =
        _selectedYear == now.year && _selectedMonth == now.month;

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        leading: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.calendar_month),
              onPressed: _showMonthYearPicker,
              tooltip: 'เลือกเดือน/ปี',
            ),
            IconButton(
              icon: const Icon(Icons.person_outline),
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('ข้อมูลผู้ใช้'),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_userName.isNotEmpty) ...[
                          Text(
                            'ชื่อ: $_userName',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                        Text(
                          'CODE: $_userCode',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('ปิด'),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
        leadingWidth: 120,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Use Icon instead of Image.asset to avoid loading issues
            const Icon(Icons.access_time_rounded, size: 24),
            const SizedBox(width: 8),
            const Text('ClockIN'),
          ],
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            onPressed: _showNotificationSettings,
            tooltip: 'การแจ้งเตือน',
          ),
          IconButton(
            icon: _isLoadingAPI
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.refresh),
            onPressed: _isLoadingAPI ? null : _fetchTimeRecordsFromAPI,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.clear();
              if (context.mounted) {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const CodeSetupScreen(),
                  ),
                );
              }
            },
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // Time Display Section
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFF46F22), Color(0xFFE55A1C)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFF46F22).withOpacity(0.3),
                    blurRadius: 15,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: StreamBuilder(
                stream: Stream.periodic(const Duration(seconds: 1)),
                builder: (context, snapshot) {
                  final now = DateTime.now();
                  final timeStr =
                      '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
                  final dateStr =
                      '${now.day} ${_getThaiMonth(now.month)} ${now.year + 543}';

                  return Column(
                    children: [
                      Text(
                        timeStr,
                        style: const TextStyle(
                          fontSize: 48,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          letterSpacing: 3,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        dateStr,
                        style: const TextStyle(
                          fontSize: 18,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),

            const SizedBox(height: 24),

            // Clock In/Out Button Section
            Container(
              width: double.infinity,
              height: 80,
              decoration: BoxDecoration(
                color: isCurrentMonth ? Colors.white : Colors.grey[200],
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: isCurrentMonth ? _clockIn : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: !isCurrentMonth
                                ? Colors.grey.withOpacity(0.3)
                                : todayRecord['timeIn']!.isEmpty
                                ? const Color(0xFF4CAF50).withOpacity(0.1)
                                : todayRecord['timeOut']!.isEmpty
                                ? const Color(0xFF2196F3).withOpacity(0.1)
                                : Colors.grey.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            !isCurrentMonth
                                ? Icons.lock_outlined
                                : todayRecord['timeIn']!.isEmpty
                                ? Icons.login_rounded
                                : todayRecord['timeOut']!.isEmpty
                                ? Icons.logout_rounded
                                : Icons.check_circle_rounded,
                            color: !isCurrentMonth
                                ? Colors.grey
                                : todayRecord['timeIn']!.isEmpty
                                ? const Color(0xFF4CAF50)
                                : todayRecord['timeOut']!.isEmpty
                                ? const Color(0xFF2196F3)
                                : Colors.grey,
                            size: 32,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    !isCurrentMonth
                                        ? 'ไม่สามารถลงเวลาได้'
                                        : todayRecord['timeIn']!.isEmpty
                                        ? 'ลงเวลาเข้างาน'
                                        : todayRecord['timeOut']!.isEmpty
                                        ? 'ลงเวลาออกงาน'
                                        : 'ลงเวลาครบแล้ว',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: !isCurrentMonth
                                          ? Colors.grey[600]
                                          : const Color(0xFF333333),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                !isCurrentMonth
                                    ? 'สามารถลงเวลาได้เฉพาะเดือนปัจจุบัน'
                                    : todayRecord['timeIn']!.isEmpty
                                    ? 'แตะเพื่อบันทึกเวลาเข้างาน'
                                    : todayRecord['timeOut']!.isEmpty
                                    ? 'แตะเพื่อบันทึกเวลาออกงาน'
                                    : 'เข้า: ${todayRecord['timeIn']} | ออก: ${todayRecord['timeOut']}',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.grey[600],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          !isCurrentMonth
                              ? Icons.lock_outlined
                              : Icons.arrow_forward_ios,
                          color: Colors.grey[400],
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 24),

            // Time Records Table
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.1),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    // Table Header
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF46F22).withOpacity(0.1),
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(16),
                          topRight: Radius.circular(16),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.history, color: Color(0xFFF46F22)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'ประวัติการลงเวลา',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFFF46F22),
                                  ),
                                ),
                                Text(
                                  '${_getThaiMonth(_selectedMonth)} ${_selectedYear + 543}',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: Colors.grey[600],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_isLoadingAPI)
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Color(0xFFF46F22),
                              ),
                            ),
                        ],
                      ),
                    ),

                    // Table Column Headers
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.grey[50],
                        border: Border(
                          bottom: BorderSide(
                            color: Colors.grey.withOpacity(0.2),
                          ),
                        ),
                      ),
                      child: const Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: Text(
                              'Date',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF333333),
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 1,
                            child: Text(
                              'Time In',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF333333),
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                          Expanded(
                            flex: 1,
                            child: Text(
                              'Time Out',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF333333),
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Table Data
                    Expanded(
                      child: _timeRecords.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.schedule_outlined,
                                    size: 64,
                                    color: Colors.grey[400],
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    'ยังไม่มีประวัติการลงเวลา',
                                    style: TextStyle(
                                      fontSize: 16,
                                      color: Colors.grey[600],
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : ListView.builder(
                              itemCount: _timeRecords.length,
                              itemBuilder: (context, index) {
                                final record = _timeRecords[index];
                                final isIncomplete = _isIncompleteRecord(
                                  record,
                                );

                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isIncomplete
                                        ? Colors.red.withOpacity(0.1)
                                        : null,
                                    border: Border(
                                      bottom: BorderSide(
                                        color: Colors.grey.withOpacity(0.1),
                                      ),
                                      left: isIncomplete
                                          ? BorderSide(
                                              color: Colors.red,
                                              width: 4,
                                            )
                                          : BorderSide.none,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        flex: 2,
                                        child: Row(
                                          children: [
                                            if (isIncomplete)
                                              Container(
                                                margin: const EdgeInsets.only(
                                                  right: 8,
                                                ),
                                                child: Icon(
                                                  Icons.warning_rounded,
                                                  color: Colors.red,
                                                  size: 16,
                                                ),
                                              ),
                                            Expanded(
                                              child: Text(
                                                record['date']!,
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  color: isIncomplete
                                                      ? Colors.red.shade700
                                                      : const Color(0xFF333333),
                                                  fontWeight: isIncomplete
                                                      ? FontWeight.bold
                                                      : FontWeight.normal,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Expanded(
                                        flex: 1,
                                        child: Text(
                                          record['timeIn']!.isEmpty
                                              ? '-'
                                              : record['timeIn']!,
                                          style: TextStyle(
                                            fontSize: 14,
                                            color: record['timeIn']!.isEmpty
                                                ? (isIncomplete
                                                      ? Colors.red.shade400
                                                      : Colors.grey[400])
                                                : const Color(0xFF4CAF50),
                                            fontWeight:
                                                record['timeIn']!.isEmpty
                                                ? FontWeight.normal
                                                : FontWeight.bold,
                                          ),
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                      Expanded(
                                        flex: 1,
                                        child: Text(
                                          record['timeOut']!.isEmpty
                                              ? '-'
                                              : record['timeOut']!,
                                          style: TextStyle(
                                            fontSize: 14,
                                            color: record['timeOut']!.isEmpty
                                                ? (isIncomplete
                                                      ? Colors.red.shade400
                                                      : Colors.grey[400])
                                                : const Color(0xFF2196F3),
                                            fontWeight:
                                                record['timeOut']!.isEmpty
                                                ? FontWeight.normal
                                                : FontWeight.bold,
                                          ),
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
