import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:io';
import 'firebase_options.dart';

// Global flag to indicate Firebase initialization failure (visible on UI)
bool firebaseInitFailed = false;

// Simple file logger for desktop debugging
void appendDebugLog(String msg) {
  try {
    final f = File('firebase_debug.log');
    f.writeAsStringSync('${DateTime.now().toIso8601String()}  $msg\n', mode: FileMode.append);
  } catch (_) {
    // ignore write errors
  }
}
const List<String> kSubjectsList = [
  'Anglisht',
  'Biologji',
  'Databaze',
  'Edukim karriere',
  'Ekonomi',
  'Fiskulture',
  'Gjeografi',
  'Gjermanisht',
  'Gjuhe shqipe',
  'Histori',
  'Matematike',
  'Programim',
  'Rrjeta',
  'Sy',
];

String _matchSubject(String raw) {
  final r = raw.trim().toLowerCase();
  if (r.isEmpty) return '';
  for (final s in kSubjectsList) {
    if (s.toLowerCase() == r) return s;
  }

  
  for (final s in kSubjectsList) {
    if (s.toLowerCase().contains(r) || r.contains(s.toLowerCase())) return s;
  }
  return '';
}

// Helper class për responsive sizing
class ResponsiveSize {
  static bool isDesktop(BuildContext context) {
    // Kontrollo nëse është desktop OS, jo madhësinë e dritares
    return Platform.isWindows || Platform.isMacOS || Platform.isLinux;
  }

  static double iconSize(BuildContext context) {
    return isDesktop(context) ? 60.0 : 80.0;
  }

  static double titleSize(BuildContext context) {
    return isDesktop(context) ? 16.0 : 26.0;
  }

  static double buttonHeight(BuildContext context) {
    return isDesktop(context) ? 28.0 : 55.0;
  }

  static double buttonPadding(BuildContext context) {
    return isDesktop(context) ? 6.0 : 14.0;
  }

  static double textScale(BuildContext context) {
    return isDesktop(context) ? 0.8 : 1.0;
  }

  static double cardWidth(BuildContext context) {
    return isDesktop(context) ? 350.0 : double.infinity;
  }

  static double cardPadding(BuildContext context) {
    return isDesktop(context) ? 8.0 : 24.0;
  }

  static double inputFieldSize(BuildContext context) {
    return isDesktop(context) ? 8.0 : 14.0;
  }
}

/// Helper function për të regjistruar ndryshimet e orarit në Firestore
Future<void> logTimetableChange({
  required String type, // 'class' ose 'teacher'
  required String target, // emri i klasës ose mësuesit
  required String action, // 'Përditësim' ose 'Fshirje'
  String? details,
}) async {
  try {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    const adminEmail = 'donikaujka2012@gmail.com';
    
    // Nëse ky është emaili i adminit, përdor 'admin' si rol
    if (user.email?.toLowerCase() == adminEmail.toLowerCase()) {
      await FirebaseFirestore.instance.collection('timetable_history').add({
        'type': type,
        'target': target,
        'action': action,
        'userName': user.displayName ?? user.email ?? 'I panjohur',
        'userEmail': user.email,
        'userRole': 'admin',
        'userId': user.uid,
        'timestamp': FieldValue.serverTimestamp(),
        'details': details,
      });
      return;
    }

    final userDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();

    final userData = userDoc.data();
    final userName = userData?['emri'] as String? ?? user.email ?? 'I panjohur';
    final userRole = userData?['roli'] as String? ?? 'mesues';

    await FirebaseFirestore.instance.collection('timetable_history').add({
      'type': type,
      'target': target,
      'action': action,
      'userName': userName,
      'userEmail': user.email,
      'userRole': userRole,
      'userId': user.uid,
      'timestamp': FieldValue.serverTimestamp(),
      'details': details,
    });
  } catch (e) {
    // Kaloni në heshtje - mos e ndërprisni procesin kryesor
  }
}

/// Helper function për të siguruar që admini ka rolin e duhur
Future<void> ensureAdminRole() async {
  try {
    const adminEmail = 'donikaujka2012@gmail.com';
    final querySnapshot = await FirebaseFirestore.instance
        .collection('users')
        .where('email', isEqualTo: adminEmail)
        .get();
    
    if (querySnapshot.docs.isNotEmpty) {
      final doc = querySnapshot.docs.first;
      final currentRole = doc['roli'] as String?;
      
      if (currentRole != 'admin') {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(doc.id)
            .update({'roli': 'admin'});
      }
    }
  } catch (e) {
    // Kaloni në heshtje
  }
}

/// Helper function për të regjistruar ndryshimet e llogarive të përdoruesve
Future<void> logUserChange({
  required String targetUserEmail,
  required String action, // 'Ndryshim të dhënash', 'Aktivizim', 'Çaktivizim', etj
  String? details,
}) async {
  try {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return;
    }

    const adminEmail = 'donikaujka2012@gmail.com';
    
    // Nëse ky është emaili i adminit, përdor 'admin' si rol
    if (user.email?.toLowerCase() == adminEmail.toLowerCase()) {
      await FirebaseFirestore.instance.collection('timetable_history').add({
        'type': 'user_account',
        'target': targetUserEmail,
        'action': action,
        'userName': user.displayName ?? user.email ?? 'I panjohur',
        'userEmail': user.email,
        'userRole': 'admin',
        'userId': user.uid,
        'timestamp': FieldValue.serverTimestamp(),
        'details': details,
      });
      return;
    }

    final userDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();

    if (!userDoc.exists) {
      // Nëse dokumenti nuk ekziston, përdor email-in si emër
      await FirebaseFirestore.instance.collection('timetable_history').add({
        'type': 'user_account',
        'target': targetUserEmail,
        'action': action,
        'userName': user.email ?? 'I panjohur',
        'userEmail': user.email,
        'userRole': 'mesues',
        'userId': user.uid,
        'timestamp': FieldValue.serverTimestamp(),
        'details': details,
      });
      return;
    }

    final userData = userDoc.data();
    final userName = userData?['emri'] as String? ?? user.email ?? 'I panjohur';
    final userRole = userData?['roli'] as String? ?? 'mesues';

    await FirebaseFirestore.instance.collection('timetable_history').add({
      'type': 'user_account',
      'target': targetUserEmail,
      'action': action,
      'userName': userName,
      'userEmail': user.email,
      'userRole': userRole,
      'userId': user.uid,
      'timestamp': FieldValue.serverTimestamp(),
      'details': details,
    });
  } catch (e) {
    // Kaloni në heshtje - mos e ndërprisni procesin kryesor
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    debugPrint('✓ Firebase initialized successfully');
  } catch (e) {
    debugPrint('✗ Firebase initialization error: $e');
    firebaseInitFailed = true;
    appendDebugLog('Firebase initialization error: $e');
  }
  
  runApp(const MenaxhimShkollorApp());
}

class MenaxhimShkollorApp extends StatelessWidget {
  const MenaxhimShkollorApp({super.key});

  @override
  Widget build(BuildContext context) {
    if (firebaseInitFailed) {
      return Scaffold(
        appBar: AppBar(title: const Text('Firebase Error')),
        body: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: const [
              Icon(Icons.error_outline, size: 72, color: Colors.red),
              SizedBox(height: 12),
              Text('Gabim: Firebase nuk u inicializua.', textAlign: TextAlign.center, style: TextStyle(fontSize: 18)),
              SizedBox(height: 8),
              Text('Kontrollo lidhjen me internetin, konfigurimin në Firebase, dhe console për mesazhe të mëtejshme.', textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Sistem Menaxhimi Shkollor',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final user = snapshot.data;
        if (user == null) {
          return const LoginScreen();
        }

        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .snapshots(),
          builder: (context, userSnapshot) {
            if (userSnapshot.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }

            final data = userSnapshot.data?.data() ?? {};
            final dataName = data['emri'] as String?;
            final dataEmail = data['email'] as String?;

            final displayName = (dataName ?? user.displayName ?? '').trim();
            final email = (dataEmail ?? user.email ?? '').trim();
            final roli = (data['roli'] as String?) ?? 'mesues';
            final aktiv = (data['aktiv'] as bool?) ?? true;

            // Nëse llogaria është çaktivizuar nga administratori
            if (!aktiv) {
              return Scaffold(
                appBar: AppBar(
                  title: const Text('Llogaria e çaktivizuar'),
                  automaticallyImplyLeading: false,
                ),
                body: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(
                        Icons.block,
                        size: 72,
                        color: Colors.red,
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Llogaria juaj është çaktivizuar nga administratori.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Ju lutem kontaktoni shkollën për më shumë informacion.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: () async {
                          await FirebaseAuth.instance.signOut();
                        },
                        child: const Text('Kthehu te hyrja'),
                      ),
                    ],
                  ),
                ),
              );
            }

            // Emri për përshëndetje
            final emriPerPershendetje =
                displayName.isNotEmpty ? displayName : 'Mësues';

            const adminEmail = 'donikaujka2012@gmail.com';

            if (roli == 'admin' || email.toLowerCase() == adminEmail) {
              final emriAdminit =
                  displayName.isNotEmpty ? displayName : 'Donika Ujka';
              return AdminHomeScreen(emriAdminit: emriAdminit);
            }

            return TeacherHomeScreen(
              emriMesuesit: emriPerPershendetje,
              uidMesuesit: user.uid,
            );
          },
        );
      },
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      // Mbyll tastjerën përpara se të hyjë në sistem
      FocusManager.instance.primaryFocus?.unfocus();
      
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );
      // Force refresh ID token so custom claims (roles) are available immediately
      try {
        final user = FirebaseAuth.instance.currentUser;
        if (user != null) {
          await user.getIdToken(true);
          appendDebugLog('Login - ID token refreshed');
        }
      } catch (e) {
        appendDebugLog('Login - Error refreshing ID token: $e');
      }
    } on FirebaseAuthException catch (e) {
      String msg = 'Ndodhi një gabim. Ju lutem provoni përsëri.';

      // Kodet më të shpeshta të gabimeve nga Firebase Auth
      if (e.code == 'user-not-found') {
        msg = 'Nuk u gjet asnjë llogari me këtë email.';
      } else if (e.code == 'wrong-password' ||
          e.code == 'invalid-credential' ||
          e.code == 'invalid-password') {
        msg = 'Email ose fjalëkalim i pasaktë.';
      } else if (e.code == 'invalid-email') {
        msg = 'Email-i është i pasaktë.';
      }

      setState(() => _error = msg);
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  

  void _goToSignUp() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SignUpScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = ResponsiveSize.isDesktop(context);
    
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/Shkolla.jpg'),
            fit: BoxFit.cover,
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(isDesktop ? 24 : 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Image.asset(
                  'assets/icon.png',
                  width: ResponsiveSize.iconSize(context),
                  height: ResponsiveSize.iconSize(context),
                ),
                const SizedBox(height: 16),
                Text(
                  'Sistem Menaxhimi Shkollor',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontSize: ResponsiveSize.titleSize(context),
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32),
                SizedBox(
                  width: ResponsiveSize.cardWidth(context),
                  child: Card(
                    elevation: 4,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(ResponsiveSize.cardPadding(context)),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextFormField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              decoration: const InputDecoration(
                                labelText: 'Email',
                                prefixIcon: Icon(Icons.email),
                                border: OutlineInputBorder(),
                              ),
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return 'Ju lutem shkruani email-in';
                                }
                                if (!value.contains('@')) {
                                  return 'Ju lutem shkruani një email të vlefshëm';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _passwordController,
                              obscureText: true,
                              decoration: const InputDecoration(
                                labelText: 'Fjalëkalimi',
                                prefixIcon: Icon(Icons.lock),
                                border: OutlineInputBorder(),
                              ),
                              validator: (value) {
                                if (value == null || value.isEmpty) {
                                  return 'Ju lutem shkruani fjalëkalimin';
                                }
                                if (value.length < 6) {
                                  return 'Fjalëkalimi duhet të ketë të paktën 6 karaktere';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 16),
                            if (_error != null) ...[
                              Text(
                                _error!,
                                style: const TextStyle(color: Colors.red),
                              ),
                              const SizedBox(height: 8),
                            ],
                            SizedBox(
                              width: double.infinity,
                              height: ResponsiveSize.buttonHeight(context),
                              child: FilledButton(
                                onPressed: _loading ? null : _login,
                                child: _loading
                                    ? const SizedBox(
                                        height: 20,
                                        width: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Text('Hyr'),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextButton(
                              onPressed: _loading ? null : _goToSignUp,
                              child: const Text('Nuk keni llogari? Regjistrohuni'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signUp() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      // Mbyll tastjerën përpara se të bëjë regjistrimin
      FocusManager.instance.primaryFocus?.unfocus();
      
      final emri = _nameController.text.trim();
      final email = _emailController.text.trim();
      final password = _passwordController.text.trim();

      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      await cred.user!.updateDisplayName(emri);

      // Cakto rolin automatikisht: ky email është gjithmonë admin
      const adminEmail = 'donikaujka2012@gmail.com';
      final roli = email.toLowerCase() == adminEmail ? 'admin' : 'mesues';

      await FirebaseFirestore.instance
          .collection('users')
          .doc(cred.user!.uid)
          .set({
        'emri': emri,
        'email': email,
        'roli': roli,
        'aktiv': true,
        'krijuarMe': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      // Pasi u krijua llogaria, AuthGate do e çojë vetë në panelin e duhur
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const AuthGate()),
        (route) => false,
      );
    } on FirebaseAuthException catch (e) {
      String msg = 'Ndodhi një gabim gjatë regjistrimit.';
      if (e.code == 'email-already-in-use') {
        msg = 'Ky email është tashmë i përdorur.';
      } else if (e.code == 'weak-password') {
        msg = 'Fjalëkalimi është shumë i dobët.';
      }
      setState(() => _error = msg);
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Regjistrim mësuesi'),
      ),
      body: Container(
        decoration: BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/Shkolla.jpg'),
            fit: BoxFit.cover,
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: SizedBox(
              width: ResponsiveSize.cardWidth(context),
              child: Card(
                elevation: 4,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      children: [
                        TextFormField(
                          controller: _nameController,
                          decoration: const InputDecoration(
                            labelText: 'Emri dhe mbiemri',
                            prefixIcon: Icon(Icons.person),
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Ju lutem shkruani emrin tuaj';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'Email',
                            prefixIcon: Icon(Icons.email),
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Ju lutem shkruani email-in';
                            }
                            if (!value.contains('@')) {
                              return 'Ju lutem shkruani një email të vlefshëm';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _passwordController,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: 'Fjalëkalimi',
                            prefixIcon: Icon(Icons.lock),
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Ju lutem shkruani fjalëkalimin';
                            }
                            if (value.length < 6) {
                              return 'Fjalëkalimi duhet të ketë të paktën 6 karaktere';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        if (_error != null) ...[
                          Text(
                            _error!,
                            style: const TextStyle(color: Colors.red),
                          ),
                          const SizedBox(height: 8),
                        ],
                        SizedBox(
                          width: double.infinity,
                          height: ResponsiveSize.buttonHeight(context),
                          child: FilledButton(
                            onPressed: _loading ? null : _signUp,
                            child: _loading
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Krijo llogari'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class TeacherHomeScreen extends StatefulWidget {
  final String emriMesuesit;
  final String uidMesuesit;

  const TeacherHomeScreen({
      super.key,
      required this.emriMesuesit,
      required this.uidMesuesit,
      });

  @override
  State<TeacherHomeScreen> createState() => _TeacherHomeScreenState();
}

class _TeacherHomeScreenState extends State<TeacherHomeScreen> {
  @override
  Widget build(BuildContext context) {
    final klasat = [
      '10A',
      '10B',
      '11A',
      '11B',
      '12A',
      '12B',
      '13A',
      '13B',
    ];

    return Scaffold(
      appBar: AppBar(
        leading: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Image.asset('assets/Logo.png'),
        ),
        title: const Text('Paneli i mësuesit'),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
        actions: [
          const AccountMenuButton(),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.blue.shade50,
              Colors.indigo.shade50,
            ],
          ),
        ),
        child: ResponsiveSize.isDesktop(context)
            ? Center(
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Përshëndetje, ${widget.emriMesuesit}!',
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                              ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Mirë se erdhët në sistemin e menaxhimit të shkollës.',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                fontSize: 12,
                              ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 24),
                        StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                          stream: FirebaseFirestore.instance
                              .collection('users')
                              .doc(widget.uidMesuesit)
                              .snapshots(),
                          builder: (context, snapshot) {
                            final klasaKujdestare = snapshot.data?.data()?['klasaKujdestare'] as String?;
                            
                            return Column(
                              children: [
                                if (klasaKujdestare != null) ...[
                                  Text(
                                    'Klasa kujdestari',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                          fontSize: ResponsiveSize.isDesktop(context) ? 13 : null,
                                          color: Theme.of(context).colorScheme.onSurface,
                                        ),
                                  ),
                                  const SizedBox(height: 8),
                                  SizedBox(
                                    width: 400,
                                    height: ResponsiveSize.buttonHeight(context),
                                    child: FilledButton(
                                      onPressed: () {
                                        Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                TeacherCaretakerClassScreen(
                                                  klasa: klasaKujdestare,
                                                  uidMesuesit: widget.uidMesuesit,
                                                ),
                                          ),
                                        );
                                      },
                                      child: Text(klasaKujdestare),
                                    ),
                                  ),
                                  const SizedBox(height: 20),
                                ],
                                Text(
                                  'Bordi i lajmerimeve',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        fontSize: ResponsiveSize.isDesktop(context) ? 13 : null,
                                        color: Theme.of(context).colorScheme.onSurface,
                                      ),
                                ),
                                const SizedBox(height: 8),
                                SizedBox(
                                  width: 400,
                                  height: 100,
                                  child: _NotificationsBoard(uidMesuesit: widget.uidMesuesit),
                                ),
                                const SizedBox(height: 24),
                                SizedBox(
                                  width: 400,
                                  height: ResponsiveSize.buttonHeight(context),
                                  child: FilledButton.icon(
                                    onPressed: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => TeacherPersonalTimetableScreen(
                                            uidMesuesit: widget.uidMesuesit,
                                          ),
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.schedule),
                                    label: const Text('Shiko orarin tim'),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                SizedBox(
                                  width: 400,
                                  height: ResponsiveSize.buttonHeight(context),
                                  child: FilledButton.icon(
                                    onPressed: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => const ViewEventsScreen(),
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.event),
                                    label: const Text('Shiko eventet'),
                                  ),
                                ),
                                const SizedBox(height: 20),
                                Text(
                                  'Klasat:',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(color: Theme.of(context).colorScheme.onSurface),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 0,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    for (final klasa in klasat)
                                      ActionChip(
                                        label: Text(klasa),
                                        backgroundColor: Colors.white,
                                        side: const BorderSide(color: Colors.indigo),
                                        onPressed: () {
                                          Navigator.of(context).push(
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  TeacherClassDetailsScreen(klasa: klasa),
                                            ),
                                          );
                                        },
                                      ),
                                  ],
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Përshëndetje, ${widget.emriMesuesit}!',
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Mirë se erdhët në sistemin e menaxhimit të shkollës.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                        stream: FirebaseFirestore.instance
                            .collection('users')
                            .doc(widget.uidMesuesit)
                            .snapshots(),
                        builder: (context, snapshot) {
                          final klasaKujdestare = snapshot.data?.data()?['klasaKujdestare'] as String?;
                          
                          return ListView(
                            children: [
                              if (klasaKujdestare != null) ...[
                                Text(
                                  'Klasa kujdestari',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: Theme.of(context).colorScheme.onSurface,
                                      ),
                                ),
                                const SizedBox(height: 8),
                                SizedBox(
                                  width: double.infinity,
                                  height: ResponsiveSize.buttonHeight(context),
                                  child: FilledButton(
                                    onPressed: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              TeacherCaretakerClassScreen(
                                                klasa: klasaKujdestare,
                                                uidMesuesit: widget.uidMesuesit,
                                              ),
                                        ),
                                      );
                                    },
                                    child: Text(klasaKujdestare),
                                  ),
                                ),
                                const SizedBox(height: 16),
                              ],
                              Text(
                                'Bordi i lajmerimeve',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: Theme.of(context).colorScheme.onSurface,
                                    ),
                              ),
                              const SizedBox(height: 8),
                              SizedBox(
                                height: 180,
                                child: _NotificationsBoard(uidMesuesit: widget.uidMesuesit),
                              ),
                              const SizedBox(height: 16),
                              SizedBox(
                                width: double.infinity,
                                height: ResponsiveSize.buttonHeight(context),
                                child: FilledButton.icon(
                                  onPressed: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => TeacherPersonalTimetableScreen(
                                          uidMesuesit: widget.uidMesuesit,
                                        ),
                                      ),
                                    );
                                  },
                                  icon: const Icon(Icons.schedule),
                                  label: const Text('Shiko orarin tim'),
                                ),
                              ),
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                height: ResponsiveSize.buttonHeight(context),
                                child: FilledButton.icon(
                                  onPressed: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => const ViewEventsScreen(),
                                      ),
                                    );
                                  },
                                  icon: const Icon(Icons.event),
                                  label: const Text('Shiko eventet'),
                                ),
                              ),
                              const SizedBox(height: 24),
                              Center(
                                child: Text(
                                  'Klasat:',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(color: Theme.of(context).colorScheme.onSurface),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Center(
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    for (final klasa in klasat)
                                      ActionChip(
                                        label: Text(klasa),
                                        backgroundColor: Colors.white,
                                        side: const BorderSide(color: Colors.indigo),
                                        onPressed: () {
                                          Navigator.of(context).push(
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  TeacherClassDetailsScreen(klasa: klasa),
                                            ),
                                          );
                                        },
                                      ),
                                  ],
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
      ),
    );
  }
}

class TeacherCaretakerClassScreen extends StatefulWidget {
  final String klasa;
  final String uidMesuesit;

  const TeacherCaretakerClassScreen({
    super.key,
    required this.klasa,
    required this.uidMesuesit,
  });

  @override
  State<TeacherCaretakerClassScreen> createState() =>
      _TeacherCaretakerClassScreenState();
}

class _TeacherCaretakerClassScreenState
    extends State<TeacherCaretakerClassScreen> {
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text('Klasa kujdestari - ${widget.klasa}'),
          backgroundColor: Colors.indigo,
          foregroundColor: Colors.white,
          bottom: const TabBar(
            labelStyle: TextStyle(color: Colors.white),
            unselectedLabelStyle: TextStyle(color: Colors.white70),
            tabs: [
              Tab(text: 'Lista emerore'),
              Tab(text: 'Orari'),
              Tab(text: 'Senatori'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _CaretakerClassStudentsView(klasa: widget.klasa),
            _CaretakerClassTimetableView(klasa: widget.klasa),
            _CaretakerClassSenatorView(klasa: widget.klasa),
          ],
        ),
      ),
    );
  }
}

class _CaretakerClassStudentsView extends StatefulWidget {
  final String klasa;

  const _CaretakerClassStudentsView({required this.klasa});

  @override
  State<_CaretakerClassStudentsView> createState() =>
      _CaretakerClassStudentsViewState();
}

class _CaretakerClassStudentsViewState
    extends State<_CaretakerClassStudentsView> {
  final TextEditingController _nxenesController = TextEditingController();
  String _selectedGjinia = 'M'; // Default: Mashkull

  @override
  void dispose() {
    _nxenesController.dispose();
    super.dispose();
  }

  // ignore: unused_element
  Future<void> _addStudent(String emer) async {
    if (emer.trim().isEmpty) return;

    try {
      final doc =
          FirebaseFirestore.instance.collection('listat_emerore').doc(widget.klasa);
      final snapshot = await doc.get();

      final newStudent = {
        'emer': emer.trim(),
        'gjinia': _selectedGjinia,
        'mungesat': [],
      };

      if (snapshot.exists) {
        final nxenesitRaw = snapshot.data()?['nxenesit'] as List<dynamic>? ?? [];
        final nxenesit = <Map<String, dynamic>>[];

        for (final item in nxenesitRaw) {
          if (item is Map<String, dynamic>) {
            nxenesit.add(item);
          } else if (item is String) {
            nxenesit.add({
              'emer': item,
              'gjinia': 'M',
              'mungesat': [],
            });
          }
        }
        
    
        final exists =
            nxenesit.any((n) => n['emer']?.toString().trim() == emer.trim());
        
        if (!exists) {
          nxenesit.add(newStudent);
          await doc.update({'nxenesit': nxenesit});
        }
      } else {
        await doc.set({
          'nxenesit': [newStudent],
        });
      }

      _nxenesController.clear();
      _selectedGjinia = 'M'; // Reset në default

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Nxënësi u shtua me sukses.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Nuk u arrit të shtohet nxënësi: $e')),
        );
      }
    }
  }

  // ignore: unused_element
  Future<void> _removeStudent(String emer) async {
    try {
      final doc =
          FirebaseFirestore.instance.collection('listat_emerore').doc(widget.klasa);
      final snapshot = await doc.get();

      if (snapshot.exists) {
        final nxenesit = (snapshot.data()?['nxenesit'] as List<dynamic>?)
                ?.cast<Map<String, dynamic>>() ??
            [];
        nxenesit.removeWhere((n) => n['emer']?.toString() == emer);
        await doc.update({'nxenesit': nxenesit});

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Nxënësi u fshi me sukses.')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Nuk u arrit të fshihet nxënësi: $e')),
        );
      }
    }
  }

  // ignore: unused_element
  // ignore: unused_element
  Future<void> _addAbsence(BuildContext context, String emer) async {
  // ignore: unused_element
    final arsyejaController = TextEditingController();
    int selectedOret = 1;
    
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text('Shto mungesë për $emer'),
              content: SizedBox(
                width: 400,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<int>(
                      initialValue: selectedOret,
                      decoration: const InputDecoration(
                        labelText: 'Numri i orëve',
                        border: OutlineInputBorder(),
                      ),
                      items: List.generate(
                        8,
                        (index) => DropdownMenuItem(
                          value: index + 1,
                          child: Text('${index + 1} ${index + 1 == 1 ? 'orë' : 'orë'}'),
                        ),
                      ),
                      onChanged: (value) {
                        if (value != null) {
                          setState(() {
                            selectedOret = value;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: arsyejaController,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Arsyeja e mungesës',
                        border: OutlineInputBorder(),
                        hintText: 'Lëni bosh nëse nuk ka arsye',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Mbyll'),
                ),
                TextButton(
                  onPressed: () async {
                    try {
                      final doc = FirebaseFirestore.instance
                          .collection('listat_emerore')
                          .doc(widget.klasa);
                      final snapshot = await doc.get();

                      if (snapshot.exists) {
                        final nxenesit = (snapshot.data()?['nxenesit'] as List<dynamic>?)
                                ?.cast<Map<String, dynamic>>() ??
                            [];

                        for (final nxenes in nxenesit) {
                          if (nxenes['emer'] == emer) {
                            final mungesat = (nxenes['mungesat'] as List<dynamic>?) ?? [];
                            mungesat.add({
                              'data': DateTime.now().toString().split(' ')[0],
                              'arsyeja': 'Pa arsye',
                              'oret': selectedOret,
                            });
                            nxenes['mungesat'] = mungesat;
                            break;
                          }
                        }

                        await doc.update({'nxenesit': nxenesit});

                        if (context.mounted) {
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Mungesë u shtua me sukses.')),
                          );
                        }
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Gabim: $e')),
                        );
                      }
                    }
                  },
                  child: const Text('Pa arsye'),
                ),
                FilledButton(
                  onPressed: () async {
                    if (arsyejaController.text.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Arsyeja nuk mund të jetë bosh.')),
                      );
                      return;
                    }

                    try {
                      final doc = FirebaseFirestore.instance
                          .collection('listat_emerore')
                          .doc(widget.klasa);
                      final snapshot = await doc.get();

                      if (snapshot.exists) {
                        final nxenesit = (snapshot.data()?['nxenesit'] as List<dynamic>?)
                                ?.cast<Map<String, dynamic>>() ??
                            [];

                        for (final nxenes in nxenesit) {
                          if (nxenes['emer'] == emer) {
                            final mungesat = (nxenes['mungesat'] as List<dynamic>?) ?? [];
                            mungesat.add({
                              'data': DateTime.now().toString().split(' ')[0],
                              'arsyeja': arsyejaController.text.trim(),
                              'oret': selectedOret,
                            });
                            nxenes['mungesat'] = mungesat;
                            break;
                          }
                        }

                        await doc.update({'nxenesit': nxenesit});

                        if (context.mounted) {
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Mungesë u shtua me sukses.')),
                          );
                        }
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Gabim: $e')),
                        );
                      }
                    }
                  },
                  child: const Text('Shto'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ignore: unused_element
  // ignore: unused_element
  void _showAbsencesDialog(BuildContext context, String emer, List<dynamic> mungesat) {
    // Convert and validate mungesat immediately before showing dialog
    final mungesatList = <Map<String, dynamic>>[];
    for (final item in mungesat) {
      if (item is Map<String, dynamic>) {
        mungesatList.add(item);
      } else if (item is Map) {
        mungesatList.add(Map<String, dynamic>.from(item));
      }
    }
    
    // Separate absences by reason
    final mungesatMeArsye = <Map<String, dynamic>>[];
    final mungesatPaArsye = <Map<String, dynamic>>[];
    
    for (final mungesa in mungesatList) {
      final arsyeja = (mungesa['arsyeja'] as String?)?.trim() ?? '';
      if (arsyeja == 'Pa arsye' || arsyeja.isEmpty) {
        mungesatPaArsye.add(mungesa);
      } else {
        mungesatMeArsye.add(mungesa);
      }
    }
    
    // Pass lists as final variables to avoid closure issues
    final finalMeArsye = List<Map<String, dynamic>>.from(mungesatMeArsye);
    final finalPaArsye = List<Map<String, dynamic>>.from(mungesatPaArsye);
    
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text('Mungesat e $emer'),
              content: SizedBox(
                width: 400,
                child: finalMeArsye.isEmpty && finalPaArsye.isEmpty
                    ? const Center(child: Text('Nuk ka mungesat.'))
                    : SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Section: Mungesat me arsye
                            if (finalMeArsye.isNotEmpty) ...[
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 8),
                                child: Text(
                                  'Mungesat me arsye',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                    color: Colors.blue,
                                  ),
                                ),
                              ),
                              ...finalMeArsye.asMap().entries.map((entry) {
                                final index = entry.key;
                                final mungesa = entry.value;
                                
                                return Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text('Data: ${mungesa['data'] ?? 'N/A'}'),
                                                  const SizedBox(height: 4),
                                                  Text('Orët: ${mungesa['oret'] ?? 'N/A'}'),
                                                  const SizedBox(height: 4),
                                                  Text('Arsyeja: ${mungesa['arsyeja'] ?? 'N/A'}'),
                                                ],
                                              ),
                                            ),
                                            IconButton(
                                              icon: const Icon(Icons.delete, color: Colors.red),
                                              tooltip: 'Fshi mungesën',
                                              onPressed: () async {
                                                final confirm = await showDialog<bool>(
                                                  context: context,
                                                  builder: (context) {
                                                    return AlertDialog(
                                                      title: const Text('Konfirmo fshirjen'),
                                                      content: const Text('A jeni i sigurt që dëshironi të fshini këtë mungesë?'),
                                                      actions: [
                                                        TextButton(
                                                          onPressed: () => Navigator.pop(context, false),
                                                          child: const Text('Jo'),
                                                        ),
                                                        FilledButton(
                                                          onPressed: () => Navigator.pop(context, true),
                                                          child: const Text('Po, fshi'),
                                                        ),
                                                      ],
                                                    );
                                                  },
                                                ) ?? false;

                                                if (!confirm) return;

                                                try {
                                                  final doc = FirebaseFirestore.instance
                                                      .collection('listat_emerore')
                                                      .doc(widget.klasa);
                                                  final snapshot = await doc.get();

                                                  if (snapshot.exists) {
                                                    final nxenesit = (snapshot.data()?['nxenesit'] as List<dynamic>?)
                                                            ?.cast<Map<String, dynamic>>() ??
                                                        [];

                                                    for (final nxenes in nxenesit) {
                                                      if (nxenes['emer'] == emer) {
                                                        final mungesatList = (nxenes['mungesat'] as List<dynamic>?) ?? [];
                                                        // Find and remove the matching absence
                                                        for (int i = 0; i < mungesatList.length; i++) {
                                                          final m = mungesatList[i];
                                                          if (m is Map<String, dynamic> &&
                                                              m['data'] == mungesa['data'] &&
                                                              m['oret'] == mungesa['oret'] &&
                                                              m['arsyeja'] == mungesa['arsyeja']) {
                                                            mungesatList.removeAt(i);
                                                            break;
                                                          }
                                                        }
                                                        nxenes['mungesat'] = mungesatList;
                                                        break;
                                                      }
                                                    }

                                                    await doc.update({'nxenesit': nxenesit});

                                                    if (context.mounted) {
                                                      setState(() {
                                                        finalMeArsye.removeAt(index);
                                                      });
                                                      ScaffoldMessenger.of(context).showSnackBar(
                                                        const SnackBar(content: Text('Mungesë u fshi me sukses.')),
                                                      );
                                                    }
                                                  }
                                                } catch (e) {
                                                  if (context.mounted) {
                                                    ScaffoldMessenger.of(context).showSnackBar(
                                                      SnackBar(content: Text('Gabim: $e')),
                                                    );
                                                  }
                                                }
                                              },
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                            ],
                            
                            // Section: Mungesat pa arsye
                            if (finalPaArsye.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 8),
                                child: Text(
                                  'Mungesat pa arsye',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                    color: Colors.orange,
                                  ),
                                ),
                              ),
                              ...finalPaArsye.asMap().entries.map((entry) {
                                final index = entry.key;
                                final mungesa = entry.value;
                                
                                return Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text('Data: ${mungesa['data'] ?? 'N/A'}'),
                                                  const SizedBox(height: 4),
                                                  Text('Orët: ${mungesa['oret'] ?? 'N/A'}'),
                                                ],
                                              ),
                                            ),
                                            IconButton(
                                              icon: const Icon(Icons.delete, color: Colors.red),
                                              tooltip: 'Fshi mungesën',
                                              onPressed: () async {
                                                final confirm = await showDialog<bool>(
                                                  context: context,
                                                  builder: (context) {
                                                    return AlertDialog(
                                                      title: const Text('Konfirmo fshirjen'),
                                                      content: const Text('A jeni i sigurt që dëshironi të fshini këtë mungesë?'),
                                                      actions: [
                                                        TextButton(
                                                          onPressed: () => Navigator.pop(context, false),
                                                          child: const Text('Jo'),
                                                        ),
                                                        FilledButton(
                                                          onPressed: () => Navigator.pop(context, true),
                                                          child: const Text('Po, fshi'),
                                                        ),
                                                      ],
                                                    );
                                                  },
                                                ) ?? false;

                                                if (!confirm) return;

                                                try {
                                                  final doc = FirebaseFirestore.instance
                                                      .collection('listat_emerore')
                                                      .doc(widget.klasa);
                                                  final snapshot = await doc.get();

                                                  if (snapshot.exists) {
                                                    final nxenesit = (snapshot.data()?['nxenesit'] as List<dynamic>?)
                                                            ?.cast<Map<String, dynamic>>() ??
                                                        [];

                                                    for (final nxenes in nxenesit) {
                                                      if (nxenes['emer'] == emer) {
                                                        final mungesatList = (nxenes['mungesat'] as List<dynamic>?) ?? [];
                                                        // Find and remove the matching absence
                                                        for (int i = 0; i < mungesatList.length; i++) {
                                                          final m = mungesatList[i];
                                                          if (m is Map<String, dynamic> &&
                                                              m['data'] == mungesa['data'] &&
                                                              m['oret'] == mungesa['oret'] &&
                                                              (m['arsyeja'] as String?)?.trim().isEmpty != false) {
                                                            mungesatList.removeAt(i);
                                                            break;
                                                          }
                                                        }
                                                        nxenes['mungesat'] = mungesatList;
                                                        break;
                                                      }
                                                    }

                                                    await doc.update({'nxenesit': nxenesit});

                                                    if (context.mounted) {
                                                      setState(() {
                                                        finalPaArsye.removeAt(index);
                                                      });
                                                      ScaffoldMessenger.of(context).showSnackBar(
                                                        const SnackBar(content: Text('Mungesë u fshi me sukses.')),
                                                      );
                                                    }
                                                  }
                                                } catch (e) {
                                                  if (context.mounted) {
                                                    ScaffoldMessenger.of(context).showSnackBar(
                                                      SnackBar(content: Text('Gabim: $e')),
                                                    );
                                                  }
                                                }
                                              },
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                            ],
                          ],
                        ),
                      ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Mbyll'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('listat_emerore')
          .doc(widget.klasa)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final data = snapshot.data?.data() ?? {};
        final listaRaw = (data['nxenesit'] as List<dynamic>?) ?? [];
        
        // Konvertoji listën në Map objektesh
        final lista = <Map<String, dynamic>>[];
        for (final item in listaRaw) {
          if (item is Map<String, dynamic>) {
            lista.add(item);
          }
        }

        final sortedLista = [...lista]
          ..sort(
            (a, b) => (a['emer'] as String? ?? '')
                .toLowerCase()
                .compareTo((b['emer'] as String? ?? '').toLowerCase()),
          );

        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: sortedLista.isEmpty
                    ? const Center(
                        child: Text('Nuk ka nxënës në këtë listë.'),
                      )
                    : ListView.separated(
                        itemCount: sortedLista.length,
                        separatorBuilder: (context, index) =>
                            const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final student = sortedLista[index];
                          final emer = student['emer'] as String? ?? '';
                          final gjinia = student['gjinia'] as String? ?? 'M';
                          final mungesat = (student['mungesat'] as List<dynamic>?) ?? [];
                          
                          return ListTile(
                            leading: CircleAvatar(
                              child: Text(
                                emer.isNotEmpty ? emer[0].toUpperCase() : '?',
                              ),
                            ),
                            title: Text(emer),
                            subtitle: Text('Gjinia: ${gjinia == 'M' ? 'Mashkull' : 'Femër'} | Mungesat: ${mungesat.length}'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.add_circle, color: Colors.orange),
                                  tooltip: 'Shto mungesë',
                                  onPressed: () => _addAbsence(context, emer),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.description, color: Colors.blue),
                                  tooltip: 'Shiko mungesat',
                                  onPressed: () {
                                    _showAbsencesDialog(context, emer, mungesat);
                                  },
                                ),
                              ],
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
  }
}

class _CaretakerClassTimetableView extends StatefulWidget {
  final String klasa;

  const _CaretakerClassTimetableView({required this.klasa});

  @override
  State<_CaretakerClassTimetableView> createState() =>
      _CaretakerClassTimetableViewState();
}

class _CaretakerClassTimetableViewState
    extends State<_CaretakerClassTimetableView> {
  late List<List<String>> _tabela;
  bool _loading = true;
  bool _saving = false;

  // Dropdown state: subjects and selected teacher UIDs per cell

  late List<List<String>> _selectedSubject;
  late List<List<String>> _selectedTeacherUid;
  List<Map<String, String>> _teachers = []; // {'uid','emri'}

  late List<List<TextEditingController>> _subjectControllers;
  late List<List<TextEditingController>> _teacherControllers;

  final List<String> _ditet = const [
    'E hënë',
    'E martë',
    'E mërkurë',
    'E enjte',
    'E premte',
  ];

  @override
  void initState() {
    super.initState();
    _tabela = List.generate(8, (_) => List.filled(5, '', growable: true), growable: true);
    _selectedSubject = List.generate(8, (_) => List.filled(5, ''), growable: true);
    _selectedTeacherUid = List.generate(8, (_) => List.filled(5, ''), growable: true);
    _subjectControllers = List.generate(8, (_) => List.generate(5, (_) => TextEditingController()), growable: true);
    _teacherControllers = List.generate(8, (_) => List.generate(5, (_) => TextEditingController()), growable: true);
    _init();
  }

  Future<void> _init() async {
    await _loadTeachers();
    await _loadTimetable();
    _resolveTeacherNames();
  }

  void _resolveTeacherNames() {
    for (int r = 0; r < 8; r++) {
      for (int c = 0; c < 5; c++) {
        final raw = _tabela[r][c];
        if (raw.contains(' - ')) {
          final parts = raw.split(' - ');
          final subj = _matchSubject(parts[0]);
          _selectedSubject[r][c] = subj;
          _subjectControllers[r][c].text = subj;
          final teacherName = parts.sublist(1).join(' - ').trim();
          final matches = _teachers.where((t) => (t['emri'] ?? '').toLowerCase() == teacherName.toLowerCase()).toList();
          if (matches.isNotEmpty) {
            final teacher = matches.first;
            _selectedTeacherUid[r][c] = teacher['uid']!;
            _teacherControllers[r][c].text = teacher['emri']!;
          } else {
            _selectedTeacherUid[r][c] = '';
            _teacherControllers[r][c].text = teacherName;
          }
        } else {
          final subj = _matchSubject(raw);
          _selectedSubject[r][c] = subj;
          _subjectControllers[r][c].text = subj;
        }
      }
    }
    if (mounted) setState(() {});
  }

  String _matchSubject(String raw) {
    final r = raw.trim().toLowerCase();
    if (r.isEmpty) return '';
    for (final s in kSubjectsList) {
      if (s.toLowerCase() == r) return s;
    }
    for (final s in kSubjectsList) {
      if (s.toLowerCase().contains(r) || r.contains(s.toLowerCase())) return s;
    }
    return '';
  }

  Future<void> _loadTeachers() async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .where('roli', isEqualTo: 'mesues')
          .get();

      final list = <Map<String, String>>[];
      for (final doc in snap.docs) {
        final data = doc.data();
        final emri = (data['emri'] as String?) ?? (data['displayName'] as String?) ?? doc.id;
        list.add({'uid': doc.id, 'emri': emri});
      }

      if (mounted) {
        setState(() {
          _teachers = list;
        });
      }
    } catch (e) {
      debugPrint('✗ Error loading teachers (AdminTimetableEditor): $e');
      appendDebugLog('Error loading teachers (AdminTimetableEditor): $e');
    }
  }

  Future<void> _loadTimetable() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('oraret')
          .doc(widget.klasa)
          .get();

      if (doc.exists) {
        final data = doc.data() ?? {};
        final tabela = data['tabela'] as Map<String, dynamic>? ?? {};

        // Krijo array të ri growable për të siguruar mutability
        List<List<String>> newTabela = [];
        for (int i = 0; i < 8; i++) {
          List<String> row = [];
          for (int j = 0; j < 5; j++) {
            row.add('');
          }
          newTabela.add(row);
        }

        List<String> keysDit = ['hene', 'marte', 'merkure', 'enjte', 'premte'];

        for (int col = 0; col < keysDit.length; col++) {
          final key = keysDit[col];
          final listaPerDiten = (tabela[key] as List<dynamic>?) ?? [];
          for (int row = 0; row < 8; row++) {
            if (row < listaPerDiten.length) {
              final raw = listaPerDiten[row];
              if (raw is Map<String, dynamic>) {
                final subject = (raw['subject'] as String?) ?? '';
                final teacherUid = (raw['teacherUid'] as String?) ?? '';
                final teacherName = (raw['teacherName'] as String?) ?? '';
                _selectedSubject[row][col] = _matchSubject(subject);
                _selectedTeacherUid[row][col] = teacherUid;
                _subjectControllers[row][col].text = _selectedSubject[row][col];
                if (teacherUid.isNotEmpty) {
                  final match = _teachers.where((t) => t['uid'] == teacherUid).toList();
                  if (match.isNotEmpty) {
                    _teacherControllers[row][col].text = match.first['emri']!;
                  } else {
                    _teacherControllers[row][col].text = teacherName;
                  }
                } else {
                  _teacherControllers[row][col].text = teacherName;
                }
                newTabela[row][col] = teacherName.isEmpty ? subject : '$subject - $teacherName';
              } else if (raw is String) {
                newTabela[row][col] = raw;
                // Try to parse into subject and teacher
                if (raw.contains(' - ')) {
                  final parts = raw.split(' - ');
                  _selectedSubject[row][col] = _matchSubject(parts[0]);
                  _subjectControllers[row][col].text = _selectedSubject[row][col];
                  // teacher name -> uid mapping will be resolved after teachers load
                  final teacherName = parts.sublist(1).join(' - ').trim();
                  _teacherControllers[row][col].text = teacherName;
                } else {
                  _selectedSubject[row][col] = _matchSubject(raw);
                  _subjectControllers[row][col].text = _selectedSubject[row][col];
                }
              }
            }
          }
        }

        setState(() {
          _tabela = newTabela;
        });
      }
    } catch (e) {
      appendDebugLog('Error loading timetable for class ${widget.klasa}: $e');
      debugPrint('✗ Error loading timetable for class ${widget.klasa}: $e');
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  

  Future<void> _saveTimetable() async {
    setState(() {
      _saving = true;
    });

    List<String> keysDit = ['hene', 'marte', 'merkure', 'enjte', 'premte'];
    final Map<String, List<dynamic>> tabelaPerFirestore = {};

    // Build class timetable strings from selected subject + teacher name
    for (int col = 0; col < keysDit.length; col++) {
      final key = keysDit[col];
      final List<dynamic> listaPerDiten = [];
      for (int row = 0; row < 8; row++) {
        final subject = _selectedSubject[row][col].trim();
        final teacherUid = _selectedTeacherUid[row][col];
        final teacherName = (() {
          final m = _teachers.where((t) => t['uid'] == teacherUid).toList();
          return m.isNotEmpty ? (m.first['emri'] ?? '') : '';
        })();
        if (subject.isEmpty) {
          listaPerDiten.add('');
        } else {
          listaPerDiten.add({
            'subject': subject,
            'teacherUid': teacherUid,
            'teacherName': teacherName,
          });
        }
      }
      tabelaPerFirestore[key] = listaPerDiten;
    }

    try {
      // First, collect all new assignments we want to make
      final Map<String, Map<String, dynamic>> newAssignments = {}; // uid -> {row, col, subject, class}
      for (int r = 0; r < 8; r++) {
        for (int c = 0; c < 5; c++) {
          final teacherUid = _selectedTeacherUid[r][c];
          final subject = _selectedSubject[r][c].trim();
          if (teacherUid.isEmpty || subject.isEmpty) continue;
          if (!newAssignments.containsKey(teacherUid)) {
            newAssignments[teacherUid] = {};
          }
          newAssignments[teacherUid] = {
            'row': r,
            'col': c,
            'subject': subject,
            'class': widget.klasa,
          };
        }
      }

      // Check for conflicts FIRST before saving anything - FETCH FRESH DATA
      for (final entry in newAssignments.entries) {
        final teacherUid = entry.key;
        final assignment = entry.value;
        final row = assignment['row'] as int;
        final col = assignment['col'] as int;
        final klasaNum = assignment['class'] as String;

        // Fetch the LATEST state from Firestore to check real conflicts (not cached)
        final teacherDoc = await FirebaseFirestore.instance.collection('oraret_mesues').doc(teacherUid).get(const GetOptions(source: Source.server));
        if (teacherDoc.exists) {
          final data = teacherDoc.data() ?? {};
          final tabela = data['tabela'] as Map<String, dynamic>? ?? {};
          List<String> keysDit = ['hene', 'marte', 'merkure', 'enjte', 'premte'];
          
          if (col < keysDit.length) {
            final k = keysDit[col];
            final lista = (tabela[k] as List<dynamic>?) ?? [];
            
            if (row < lista.length) {
              final item = lista[row];
              String current = '';
              
              if (item is Map<String, dynamic>) {
                final subject = (item['subject'] as String?) ?? '';
                final teacherName = (item['teacherName'] as String?) ?? '';
                if (subject.isNotEmpty && teacherName.isNotEmpty) {
                  current = '$subject - $teacherName';
                } else {
                  current = subject;
                }
              } else if (item is String) {
                current = item;
              }
              
              // If teacher already has something in that slot that's NOT for this class, it's a conflict
              if (current.isNotEmpty && !current.contains('Klasa $klasaNum')) {
                if (!mounted) {
                  setState(() { _saving = false; });
                  return;
                }
                // Show error dialog
                await showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Konflikt mesuesi'),
                    content: Text('Mësuesja/si ${(() { final m = _teachers.where((t) => t['uid'] == teacherUid).toList(); return m.isNotEmpty ? (m.first['emri'] ?? '') : ''; })()} është caktuar tashmë në një tjetër klasë në orën ${row+1}, ${_ditet[col]}.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK')),
                    ],
                  ),
                );
                setState(() {
                  _saving = false;
                });
                return; // STOP everything here if conflict
              }
            }
          }
        }
      }

      // If we reach here, no conflicts - save the timetable data
      // (tabelaPerFirestore already built above)
      await FirebaseFirestore.instance
          .collection('oraret')
          .doc(widget.klasa)
          .set({
        'klasa': widget.klasa,
        'tabela': tabelaPerFirestore,
        'perditesuarMe': FieldValue.serverTimestamp(),
      });
      // (tabelaPerFirestore already built above)
      await FirebaseFirestore.instance
          .collection('oraret')
          .doc(widget.klasa)
          .set({
        'klasa': widget.klasa,
        'tabela': tabelaPerFirestore,
        'perditesuarMe': FieldValue.serverTimestamp(),
      });

      // Update teacher timetables: fetch all teacher docs, then update
      final Map<String, List<List<String>>> teacherTimetables = {};
      
      // Fetch all existing teacher timetables
      for (final t in _teachers) {
        final uid = t['uid']!;
        final doc = await FirebaseFirestore.instance.collection('oraret_mesues').doc(uid).get();
        List<List<String>> grid = List.generate(8, (_) => List.filled(5, ''));
        if (doc.exists) {
          final data = doc.data() ?? {};
          final tabela = data['tabela'] as Map<String, dynamic>? ?? {};
          List<String> keysDit = ['hene', 'marte', 'merkure', 'enjte', 'premte'];
          for (int c = 0; c < keysDit.length; c++) {
            final k = keysDit[c];
            final lista = (tabela[k] as List<dynamic>?) ?? [];
            for (int r = 0; r < 8; r++) {
              if (r < lista.length) {
                final item = lista[r];
                if (item is Map<String, dynamic>) {
                  final subject = (item['subject'] as String?) ?? '';
                  final teacherName = (item['teacherName'] as String?) ?? '';
                  if (subject.isNotEmpty && teacherName.isNotEmpty) {
                    grid[r][c] = '$subject - $teacherName';
                  } else {
                    grid[r][c] = subject;
                  }
                } else if (item is String) {
                  grid[r][c] = item;
                }
              }
            }
          }
        }
        teacherTimetables[uid] = grid;
      }

      // Clear assignments for this class and apply new assignments
      for (int r = 0; r < 8; r++) {
        for (int c = 0; c < 5; c++) {
          final teacherUid = _selectedTeacherUid[r][c];
          final subject = _selectedSubject[r][c].trim();
          
          // Clear old assignment for this class from all teachers
          for (final t in _teachers) {
            final uid = t['uid']!;
            final grid = teacherTimetables[uid]!;
            final val = grid[r][c];
            if (val.contains('Klasa ${widget.klasa}')) {
              grid[r][c] = '';
            }
          }
          
          // Add new assignment if exists
          if (teacherUid.isNotEmpty && subject.isNotEmpty) {
            final grid = teacherTimetables[teacherUid];
            if (grid == null) {
              // Teacher not in list - fetch doc
              final doc = await FirebaseFirestore.instance.collection('oraret_mesues').doc(teacherUid).get();
              List<List<String>> newGrid = List.generate(8, (_) => List.filled(5, ''));
              if (doc.exists) {
                final data = doc.data() ?? {};
                final tabela = data['tabela'] as Map<String, dynamic>? ?? {};
                List<String> keysDit = ['hene', 'marte', 'merkure', 'enjte', 'premte'];
                for (int cc = 0; cc < keysDit.length; cc++) {
                  final k = keysDit[cc];
                  final lista = (tabela[k] as List<dynamic>?) ?? [];
                  for (int rr = 0; rr < 8; rr++) {
                    if (rr < lista.length) {
                      final item = lista[rr];
                      if (item is Map<String, dynamic>) {
                        final subj = (item['subject'] as String?) ?? '';
                        final name = (item['teacherName'] as String?) ?? '';
                        newGrid[rr][cc] = name.isNotEmpty ? '$subj - $name' : subj;
                      } else if (item is String) {
                        newGrid[rr][cc] = item;
                      }
                    }
                  }
                }
              }
              teacherTimetables[teacherUid] = newGrid;
            }
            teacherTimetables[teacherUid]![r][c] = '$subject - Klasa ${widget.klasa}';
          }
        }
      }

      // Write back teacher timetables
      for (final entry in teacherTimetables.entries) {
        final uid = entry.key;
        final grid = entry.value;
        final Map<String, List<String>> tabelaForFs = {};
        List<String> keys = ['hene','marte','merkure','enjte','premte'];
        for (int c = 0; c < keys.length; c++) {
          final List<String> lst = [];
          for (int r = 0; r < 8; r++) {
            lst.add(grid[r][c]);
          }
          tabelaForFs[keys[c]] = lst;
        }
        await FirebaseFirestore.instance.collection('oraret_mesues').doc(uid).set({
          'uid': uid,
          'tabela': tabelaForFs,
          'perditesuarMe': FieldValue.serverTimestamp(),
        });
      }

      // Log the change
      await logTimetableChange(
        type: 'class',
        target: 'Klasa ${widget.klasa}',
        action: 'Përditësim',
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Orari u ruajt me sukses.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ndodhi një gabim gjatë ruajtjes.')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return _loading
        ? const Center(child: CircularProgressIndicator())
        : Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tabela e orarit (e redaktueshme).',
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: 800,
                        child: SingleChildScrollView(
                          child: Table(
                            key: ValueKey('timetable_${_tabela.hashCode}'),
                            border: TableBorder.all(color: Colors.grey),
                            defaultColumnWidth: const FlexColumnWidth(),
                          children: [
                            TableRow(
                              decoration: BoxDecoration(
                                color: Colors.grey.shade200,
                              ),
                              children: [
                                const Padding(
                                  padding: EdgeInsets.all(8.0),
                                  child: Text(
                                    'Ora',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                                ..._ditet.map(
                                  (d) => Padding(
                                    padding: const EdgeInsets.all(8.0),
                                    child: Text(
                                      d,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            for (int row = 0; row < 8; row++)
                              TableRow(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.all(8.0),
                                    child: Text(
                                      'Ora ${row + 1}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w500,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                  for (int col = 0; col < 5; col++)
                                                        Padding(
                                                          padding: const EdgeInsets.all(2.0),
                                                          child: SizedBox(
                                                            height: 48,
                                                            child: Row(
                                                              children: [
                                                                Expanded(
                                                                  flex: 6,
                                                                  child: Autocomplete<String>(
                                                                    initialValue: TextEditingValue(text: _subjectControllers[row][col].text),
                                                                    optionsBuilder: (TextEditingValue textEditingValue) {
                                                                      if (textEditingValue.text == '') {
                                                                        return kSubjectsList;
                                                                      }
                                                                      return kSubjectsList.where((s) => s.toLowerCase().contains(textEditingValue.text.toLowerCase()));
                                                                    },
                                                                    onSelected: (selection) {
                                                                      setState(() {
                                                                        _selectedSubject[row][col] = selection;
                                                                        _subjectControllers[row][col].text = selection;
                                                                      });
                                                                    },
                                                                    fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
                                                                      controller.text = _subjectControllers[row][col].text;
                                                                      return TextField(
                                                                        controller: controller,
                                                                        focusNode: focusNode,
                                                                        decoration: const InputDecoration(
                                                                          isDense: true,
                                                                          contentPadding: EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                                                                          border: OutlineInputBorder(),
                                                                          hintText: 'Lënda',
                                                                        ),
                                                                        onChanged: (v) {},
                                                                      );
                                                                    },
                                                                  ),
                                                                ),
                                                                const SizedBox(width: 6),
                                                                Expanded(
                                                                  flex: 5,
                                                                  child: Autocomplete<String>(
                                                                    initialValue: TextEditingValue(text: _teacherControllers[row][col].text),
                                                                    optionsBuilder: (TextEditingValue textEditingValue) {
                                                                      final list = _teachers.map((t) => t['emri'] ?? '').toList();
                                                                      if (textEditingValue.text == '') return list;
                                                                      return list.where((s) => s.toLowerCase().contains(textEditingValue.text.toLowerCase()));
                                                                    },
                                                                    onSelected: (selection) {
                                                                      final matches = _teachers.where((t) => (t['emri'] ?? '').toLowerCase() == selection.toLowerCase()).toList();
                                                                      final selUid = matches.isNotEmpty ? matches.first['uid']! : '';
                                                                      setState(() {
                                                                        _teacherControllers[row][col].text = selection;
                                                                        _selectedTeacherUid[row][col] = selUid;
                                                                      });
                                                                    },
                                                                    fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
                                                                      controller.text = _teacherControllers[row][col].text;
                                                                      return TextField(
                                                                        controller: controller,
                                                                        focusNode: focusNode,
                                                                        decoration: const InputDecoration(
                                                                          isDense: true,
                                                                          contentPadding: EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                                                                          border: OutlineInputBorder(),
                                                                          hintText: 'Mësues',
                                                                        ),
                                                                        onChanged: (v) {},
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
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _saveTimetable,
                    icon: _saving
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.save),
                    label: Text(_saving ? 'Duke ruajtur...' : 'Ruaj orarin'),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          );
  }
}
class AdminHomeScreen extends StatelessWidget {
  final String emriAdminit;

  const AdminHomeScreen({super.key, required this.emriAdminit});

  void _openSendNotification(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SendNotificationScreen(emriAdminit: emriAdminit),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Image.asset('assets/Logo.png'),
        ),
        title: const Text('Paneli i drejtuesit'),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
        actions: [
          const AccountMenuButton(),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.blue.shade50,
              Colors.indigo.shade50,
            ],
          ),
        ),
        child: ResponsiveSize.isDesktop(context)
            ? Center(
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Përshëndetje, $emriAdminit!',
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                fontSize: ResponsiveSize.isDesktop(context) ? 18 : null,
                              ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Jeni në panelin e drejtuesit të faqes.',
                          style: TextStyle(
                            fontSize: ResponsiveSize.isDesktop(context) ? 12 : null,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          width: 400,
                          height: ResponsiveSize.buttonHeight(context),
                          child: FilledButton.icon(
                            onPressed: () => _openSendNotification(context),
                            icon: const Icon(Icons.campaign),
                            label: const Text('Dërgo lajmerim'),
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: 400,
                          height: ResponsiveSize.buttonHeight(context),
                          child: FilledButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const ManageTimetablesScreen(),
                                ),
                              );
                            },
                            icon: const Icon(Icons.schedule),
                            label: const Text('Shiko / menaxho oraret'),
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: 400,
                          height: ResponsiveSize.buttonHeight(context),
                          child: FilledButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const ManageEventsScreen(),
                                ),
                              );
                            },
                            icon: const Icon(Icons.event),
                            label: const Text('Shiko / menaxho eventet'),
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: 400,
                          height: ResponsiveSize.buttonHeight(context),
                          child: FilledButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const ManageClassListsScreen(),
                                ),
                              );
                            },
                            icon: const Icon(Icons.list),
                            label: const Text('Shiko / menaxho listat emerore'),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Klasat:',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(color: Theme.of(context).colorScheme.onSurface),
                        ),
                        const SizedBox(height: 8),
                          Center(
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              children: [
                                for (final klasa in const [
                                  '10A',
                                  '10B',
                                  '11A',
                                  '11B',
                                  '12A',
                                  '12B',
                                  '13A',
                                  '13B',
                                ])
                                  ActionChip(
                                    label: Text(klasa),
                                    backgroundColor: Colors.white,
                                    side: const BorderSide(color: Colors.indigo),
                                    onPressed: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              TeacherClassDetailsScreen(klasa: klasa),
                                        ),
                                      );
                                    },
                                  ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 24),
                        Text(
                          'Përdoruesit:',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(color: Theme.of(context).colorScheme.onSurface),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: 600,
                          height: 300,
                          child: const _UserListWidget(),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Përshëndetje, $emriAdminit!',
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Jeni në panelin e drejtuesit të faqes.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: ResponsiveSize.buttonHeight(context),
                      child: FilledButton.icon(
                        onPressed: () => _openSendNotification(context),
                        icon: const Icon(Icons.campaign),
                        label: const Text('Dërgo lajmerim'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: ResponsiveSize.buttonHeight(context),
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const ManageTimetablesScreen(),
                            ),
                          );
                        },
                        icon: const Icon(Icons.schedule),
                        label: const Text('Shiko / menaxho oraret'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: ResponsiveSize.buttonHeight(context),
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const ManageEventsScreen(),
                            ),
                          );
                        },
                        icon: const Icon(Icons.event),
                        label: const Text('Shiko / menaxho eventet'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: ResponsiveSize.buttonHeight(context),
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const ManageClassListsScreen(),
                            ),
                          );
                        },
                        icon: const Icon(Icons.list),
                        label: const Text('Shiko / menaxho listat emerore'),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Klasat:',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final klasa in const [
                          '10A',
                          '10B',
                          '11A',
                          '11B',
                          '12A',
                          '12B',
                          '13A',
                          '13B',
                        ])
                          ActionChip(
                              backgroundColor: Colors.white,
                              side: const BorderSide(color: Colors.indigo),
                            label: Text(klasa),
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      TeacherClassDetailsScreen(klasa: klasa),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Përdoruesit:',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: const _UserListWidget(),
                    ),
                  ],
                ),
              ),
        ),
      );
  }
}
class _UserListWidget extends StatefulWidget {
  const _UserListWidget();

  @override
  State<_UserListWidget> createState() => _UserListWidgetState();
}

class _UserListWidgetState extends State<_UserListWidget> {
  bool _refreshing = false;
  int _reloadKey = 0;
  int _permissionDeniedRetries = 0;
  static const int _maxPermissionRetries = 1;

  Stream<QuerySnapshot<Map<String, dynamic>>> _usersStream() {
    // Use the reload key to force StreamBuilder to recreate the subscription when needed
    return FirebaseFirestore.instance.collection('users').snapshots();
  }

  Future<void> _forceRefreshTokenAndReload() async {
    if (_refreshing) return;
    _refreshing = true;
    appendDebugLog('UserListWidget - forcing ID token refresh');
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await user.getIdToken(true);
        appendDebugLog('UserListWidget._refreshUsers - ID token refreshed');
        try {
          final idTokRes = await user.getIdTokenResult(true);
          appendDebugLog('ID token claims: ${idTokRes.claims}');
        } catch (e) {
          appendDebugLog('Error reading ID token claims: $e');
        }
        // Try a direct server fetch of the users collection to see if Firestore accepts the refreshed token
        try {
          final srvSnap = await FirebaseFirestore.instance
              .collection('users')
              .get(const GetOptions(source: Source.server));
          appendDebugLog('Direct server fetch succeeded, users count: ${srvSnap.docs.length}');
          // If server fetch worked, force stream reload to pick up data
          if (mounted) {
            setState(() {
              _reloadKey++;
            });
          }
        } catch (e) {
          appendDebugLog('Direct server fetch failed after token refresh: $e');
        }
      }
    } catch (e) {
      appendDebugLog('UserListWidget - Error refreshing token: $e');
    }
    // small delay to allow backend propagation
    await Future.delayed(const Duration(milliseconds: 800));
    if (mounted) {
      setState(() {
        _reloadKey++;
        _refreshing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      key: ValueKey(_reloadKey),
      stream: _usersStream(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          appendDebugLog('Users list error: ${snapshot.error}');
          debugPrint('✗ Users list error: ${snapshot.error}');
          final errStr = snapshot.error.toString();
          if (errStr.contains('permission-denied')) {
            // Prevent aggressive refresh loops: try once automatically, then show manual retry.
            if (_permissionDeniedRetries < _maxPermissionRetries) {
              _permissionDeniedRetries++;
              if (!_refreshing) _forceRefreshTokenAndReload();
              return const Center(child: CircularProgressIndicator());
            }

            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Nuk ke leje për të parë përdoruesit.'),
                  const SizedBox(height: 8),
                  ElevatedButton(
                    onPressed: () {
                      _permissionDeniedRetries = 0;
                      _forceRefreshTokenAndReload();
                    },
                    child: const Text('Rifresko'),
                  ),
                ],
              ),
            );
          }
        }

        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return const Center(child: Text('Nuk ka ende përdorues.'));
        }

        final docs = snapshot.data!.docs;

        return ListView.separated(
          shrinkWrap: true,
          physics: const BouncingScrollPhysics(),
          itemCount: docs.length,
          separatorBuilder: (context, index) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final doc = docs[index];
            final data = doc.data();
            final emri = data['emri'] as String? ?? 'Pa emër';
            final email = data['email'] as String? ?? '';
            final roli = data['roli'] as String? ?? 'mesues';
            final aktiv = (data['aktiv'] as bool?) ?? true;

            return ListTile(
              leading: CircleAvatar(
                child: Text(
                  emri.isNotEmpty ? emri[0].toUpperCase() : '?',
                ),
              ),
              title: Text(emri),
              subtitle: Text(email),
              trailing: IconButton(
                icon: const Icon(Icons.info_outline),
                tooltip: 'Shiko detajet',
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (_) => AlertDialog(
                      title: const Text('Detajet e përdoruesit'),
                      content: Text(
                        'Emri: $emri\nEmail: $email\nRoli: $roli\nGjendja: ${aktiv ? 'Aktiv' : 'Çaktivizuar'}',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Mbyll'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            );
          },
        );
      },
    );
  }
}

class ManageTimetablesScreen extends StatelessWidget {
  const ManageTimetablesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shiko / menaxho oraret'),
      ),
      body: ResponsiveSize.isDesktop(context)
          ? Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.blue.shade50,
                    Colors.indigo.shade50,
                  ],
                ),
              ),
              child: Center(
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Text(
                          'Zgjidh çfarë orari dëshiron të menaxhosh:',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 32),
                        SizedBox(
                          width: 350,
                          child: FilledButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const ClassTimetablesListScreen(),
                                ),
                              );
                            },
                            icon: Image.asset(
                              'assets/icon.png',
                              width: 24,
                              height: 24,
                            ),
                            label: const Text('Orari i klasave'),
                          ),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: 350,
                          child: FilledButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const TeacherTimetablesListScreen(),
                                ),
                              );
                            },
                            icon: const Icon(Icons.person),
                            label: const Text('Orari i mësuesve'),
                          ),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: 350,
                          child: FilledButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const TimetableHistoryScreen(),
                                ),
                              );
                            },
                            icon: const Icon(Icons.history),
                            label: const Text('Historiku i orarit'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          : Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.blue.shade50,
                    Colors.indigo.shade50,
                  ],
                ),
              ),
              child: Center(
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Text(
                          'Zgjidh çfarë orari dëshiron të menaxhosh:',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 28),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const ClassTimetablesListScreen(),
                                ),
                              );
                            },
                            icon: Image.asset(
                              'assets/icon.png',
                              width: 24,
                              height: 24,
                            ),
                            label: const Text('Orari i klasave'),
                          ),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const TeacherTimetablesListScreen(),
                                ),
                              );
                            },
                            icon: const Icon(Icons.person),
                            label: const Text('Orari i mësuesve'),
                          ),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const TimetableHistoryScreen(),
                                ),
                              );
                            },
                            icon: const Icon(Icons.history),
                            label: const Text('Historiku i orarit'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

/// Lista e klasave për të menaxhuar oraret e tyre (admin)
class ClassTimetablesListScreen extends StatelessWidget {
  const ClassTimetablesListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final klasat = const [
      '10A',
      '10B',
      '11A',
      '11B',
      '12A',
      '12B',
      '13A',
      '13B',
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Orari i klasave'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Zgjidh një klasë për të menaxhuar orarin:',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView.separated(
                itemCount: klasat.length,
                separatorBuilder: (context, i) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final klasa = klasat[index];
                  return FilledButton.tonal(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => AdminTimetableEditorScreen(
                            klasa: klasa,
                          ),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 8,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Klasa $klasa',
                            style: const TextStyle(fontSize: 16),
                          ),
                          const Icon(Icons.arrow_forward_ios, size: 16),
                        ],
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

/// Senator view for caretaker to assign class senator
class _CaretakerClassSenatorView extends StatefulWidget {
  final String klasa;

  const _CaretakerClassSenatorView({required this.klasa});

  @override
  State<_CaretakerClassSenatorView> createState() =>
      _CaretakerClassSenatorViewState();
}

class _CaretakerClassSenatorViewState extends State<_CaretakerClassSenatorView> {
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('listat_emerore')
          .doc(widget.klasa)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final data = snapshot.data?.data() ?? {};
        final listaRaw = (data['nxenesit'] as List<dynamic>?) ?? [];
        final senatori = (data['senator'] as String?) ?? '';
        
        // Konvertoji listën në Map objektesh
        final lista = <Map<String, dynamic>>[];
        for (final item in listaRaw) {
          if (item is Map<String, dynamic>) {
            lista.add(item);
          }
        }

        final sortedLista = [...lista]
          ..sort(
            (a, b) => (a['emer'] as String? ?? '')
                .toLowerCase()
                .compareTo((b['emer'] as String? ?? '').toLowerCase()),
          );

        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Senatori i klasës',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.indigo,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (senatori.isEmpty)
                        const Text(
                          'Asnjë senatori i zgjedhur ende',
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.grey,
                            fontStyle: FontStyle.italic,
                          ),
                        )
                      else
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  child: Text(
                                    senatori.isNotEmpty
                                        ? senatori[0].toUpperCase()
                                        : '?',
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  senatori,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete, color: Colors.red),
                              tooltip: 'Hiq senatorin',
                              onPressed: () async {
                                final messenger = ScaffoldMessenger.of(context);
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (context) => AlertDialog(
                                    title: const Text('Konfirmo'),
                                    content: const Text(
                                        'A jeni i sigurt që dëshironi të hiqni senatorin e klasës?'),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(context, false),
                                        child: const Text('Jo'),
                                      ),
                                      FilledButton(
                                        onPressed: () =>
                                            Navigator.pop(context, true),
                                        child: const Text('Po'),
                                      ),
                                    ],
                                  ),
                                ) ?? false;

                                if (!confirm) return;
                                try {
                                  await FirebaseFirestore.instance
                                      .collection('listat_emerore')
                                      .doc(widget.klasa)
                                      .update({'senator': ''});

                                  if (mounted) {
                                    messenger.showSnackBar(
                                      const SnackBar(
                                          content: Text(
                                              'Senatori u hiq me sukses.')),
                                    );
                                  }
                                } catch (e) {
                                  if (mounted) {
                                    messenger.showSnackBar(
                                      SnackBar(content: Text('Gabim: $e')),
                                    );
                                  }
                                }
                              },
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Zgjidh senatorin nga lista e mëposhtme:',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: sortedLista.isEmpty
                    ? const Center(
                        child: Text('Nuk ka nxënës në këtë listë.'),
                      )
                    : ListView.separated(
                        itemCount: sortedLista.length,
                        separatorBuilder: (context, index) =>
                            const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final student = sortedLista[index];
                          final emer = student['emer'] as String? ?? '';
                          final isSenator = emer == senatori;

                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor:
                                  isSenator ? Colors.indigo : Colors.grey,
                              child: Text(
                                emer.isNotEmpty ? emer[0].toUpperCase() : '?',
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                            title: Text(emer),
                            trailing: isSenator
                                ? const Icon(
                                    Icons.check_circle,
                                    color: Colors.indigo,
                                  )
                                : null,
                            selected: isSenator,
                            selectedTileColor:
                                Colors.indigo.withValues(alpha: 0.1),
                            onTap: () async {
                              final messenger = ScaffoldMessenger.of(context);
                              try {
                                await FirebaseFirestore.instance
                                    .collection('listat_emerore')
                                    .doc(widget.klasa)
                                    .update({'senator': emer});

                                if (mounted) {
                                  messenger.showSnackBar(
                                    SnackBar(
                                        content: Text(
                                            'Senatori u caktua: $emer')),
                                  );
                                }
                              } catch (e) {
                                if (mounted) {
                                  messenger.showSnackBar(
                                    SnackBar(content: Text('Gabim: $e')),
                                  );
                                }
                              }
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Ekrani ku administratori plotëson/ndryshon orarin për një klasë të caktuar
class AdminTimetableEditorScreen extends StatefulWidget {
  final String klasa;

  const AdminTimetableEditorScreen({super.key, required this.klasa});

  @override
  State<AdminTimetableEditorScreen> createState() =>
      _AdminTimetableEditorScreenState();
}

class _AdminTimetableEditorScreenState
    extends State<AdminTimetableEditorScreen> {
  // 8 rreshta (ora 1-8) x 5 kolona (e hënë - e premte)
  late List<List<String>> _tabela;
  bool _loading = true;
  bool _saving = false;

  final List<String> _ditet = const [
    'E hënë',
    'E martë',
    'E mërkurë',
    'E enjte',
    'E premte',
  ];

  // use top-level kSubjectsList

  late List<List<String>> _selectedSubject;
  late List<List<String>> _selectedTeacherUid;
  List<Map<String, String>> _teachers = []; // {'uid','emri'}
  late List<List<TextEditingController>> _subjectControllers;
  late List<List<TextEditingController>> _teacherControllers;

  @override
  void initState() {
    super.initState();
    _tabela = List.generate(8, (_) => List.filled(5, '', growable: true), growable: true);
    _selectedSubject = List.generate(8, (_) => List.filled(5, ''), growable: true);
    _selectedTeacherUid = List.generate(8, (_) => List.filled(5, ''), growable: true);
    _subjectControllers = List.generate(8, (_) => List.generate(5, (_) => TextEditingController()), growable: true);
    _teacherControllers = List.generate(8, (_) => List.generate(5, (_) => TextEditingController()), growable: true);
    _init();
  }

  Future<void> _init() async {
    await _loadTeachers();
    await _loadTimetable();
    _resolveTeacherNames();
  }

  void _resolveTeacherNames() {
    for (int r = 0; r < 8; r++) {
      for (int c = 0; c < 5; c++) {
        final raw = _tabela[r][c];
        if (raw.contains(' - ')) {
          final parts = raw.split(' - ');
          final subj = _matchSubject(parts[0]);
          _selectedSubject[r][c] = subj;
          _subjectControllers[r][c].text = subj;
          final teacherName = parts.sublist(1).join(' - ').trim();
          final matches = _teachers.where((t) => (t['emri'] ?? '').toLowerCase() == teacherName.toLowerCase()).toList();
          if (matches.isNotEmpty) {
            final teacher = matches.first;
            _selectedTeacherUid[r][c] = teacher['uid']!;
            _teacherControllers[r][c].text = teacher['emri']!;
          } else {
            _selectedTeacherUid[r][c] = '';
            _teacherControllers[r][c].text = teacherName;
          }
        } else {
          final subj = _matchSubject(raw);
          _selectedSubject[r][c] = subj;
          _subjectControllers[r][c].text = subj;
        }
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _loadTeachers() async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .where('roli', isEqualTo: 'mesues')
          .get();

      final list = <Map<String, String>>[];
      for (final doc in snap.docs) {
        final data = doc.data();
        final emri = (data['emri'] as String?) ?? (data['displayName'] as String?) ?? doc.id;
        list.add({'uid': doc.id, 'emri': emri});
      }

      if (mounted) {
        setState(() {
          _teachers = list;
        });
      }
    } catch (e) {
      debugPrint('✗ Error loading teachers (AdminTimetableEditor): $e');
      appendDebugLog('Error loading teachers (AdminTimetableEditor): $e');
    }
  }

  Future<void> _loadTimetable() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('oraret')
          .doc(widget.klasa)
          .get();

      if (doc.exists) {
        final data = doc.data() ?? {};
        final tabela = data['tabela'] as Map<String, dynamic>? ?? {};

        // Krijo array të ri growable
        List<List<String>> newTabela = [];
        for (int i = 0; i < 8; i++) {
          List<String> row = [];
          for (int j = 0; j < 5; j++) {
            row.add('');
          }
          newTabela.add(row);
        }

        List<String> keysDit = ['hene', 'marte', 'merkure', 'enjte', 'premte'];

        for (int col = 0; col < keysDit.length; col++) {
          final key = keysDit[col];
          final listaPerDiten = (tabela[key] as List<dynamic>?) ?? [];
          for (int row = 0; row < 8; row++) {
            if (row < listaPerDiten.length) {
              final raw = listaPerDiten[row];
              if (raw is Map<String, dynamic>) {
                final subject = (raw['subject'] as String?) ?? ''; 
                final teacherUid = (raw['teacherUid'] as String?) ?? '';
                final teacherName = (raw['teacherName'] as String?) ?? '';
                _selectedSubject[row][col] = _matchSubject(subject);
                _selectedTeacherUid[row][col] = teacherUid;
                _subjectControllers[row][col].text = _selectedSubject[row][col];
                if (teacherUid.isNotEmpty) {
                  final m = _teachers.where((t) => t['uid'] == teacherUid).toList();
                  if (m.isNotEmpty) {
                    _teacherControllers[row][col].text = m.first['emri']!;
                  } else {
                    _teacherControllers[row][col].text = teacherName;
                  }
                } else {
                  _teacherControllers[row][col].text = teacherName;
                }
                newTabela[row][col] = teacherName.isEmpty ? subject : '$subject - $teacherName';
              } else if (raw is String) {
                newTabela[row][col] = raw;
                if (raw.contains(' - ')) {
                  final parts = raw.split(' - ');
                  _selectedSubject[row][col] = _matchSubject(parts[0]);
                  _subjectControllers[row][col].text = _selectedSubject[row][col];
                  final teacherName = parts.sublist(1).join(' - ').trim();
                  _teacherControllers[row][col].text = teacherName;
                } else {
                  _selectedSubject[row][col] = _matchSubject(raw);
                  _subjectControllers[row][col].text = _selectedSubject[row][col];
                }
              }
            }
          }
        }

        setState(() {
          _tabela = newTabela;
        });
      }
    } catch (e) {
      appendDebugLog('Error loading timetable (AdminTimetableEditor) for class ${widget.klasa}: $e');
      debugPrint('✗ Error loading timetable (AdminTimetableEditor) for class ${widget.klasa}: $e');
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _saveTimetable() async {
    setState(() {
      _saving = true;
    });

    // Konvertojmë nga forma 8x5 në një hartë me çelësa për çdo ditë
    List<String> keysDit = ['hene', 'marte', 'merkure', 'enjte', 'premte'];
    final Map<String, List<dynamic>> tabelaPerFirestore = {};

    // Build class timetable objects from selected subject + teacher info
    for (int col = 0; col < keysDit.length; col++) {
      final key = keysDit[col];
      final List<dynamic> listaPerDiten = [];
      for (int row = 0; row < 8; row++) {
        final subject = _selectedSubject[row][col].trim();
        final teacherUid = _selectedTeacherUid[row][col];
        final teacherName = _teachers.firstWhere(
                (t) => t['uid'] == teacherUid,
                orElse: () => {'uid': '', 'emri': ''})['emri'] ?? '';
        if (subject.isEmpty) {
          listaPerDiten.add('');
        } else {
          listaPerDiten.add({
            'subject': subject,
            'teacherUid': teacherUid,
            'teacherName': teacherName,
          });
        }
      }
      tabelaPerFirestore[key] = listaPerDiten;
    }

    try {
      // Check for conflicts BEFORE saving anything
      final Map<String, List<List<String>>> teacherTimetables = {};
      for (final t in _teachers) {
        final uid = t['uid']!;
        final doc = await FirebaseFirestore.instance.collection('oraret_mesues').doc(uid).get();
        List<List<String>> grid = List.generate(8, (_) => List.filled(5, ''));
        if (doc.exists) {
          final data = doc.data() ?? {};
          final tabela = data['tabela'] as Map<String, dynamic>? ?? {};
          List<String> keys = ['hene','marte','merkure','enjte','premte'];
          for (int c = 0; c < keys.length; c++) {
            final k = keys[c];
            final lista = (tabela[k] as List<dynamic>?) ?? [];
            for (int r = 0; r < 8; r++) {
              if (r < lista.length) {
                final item = lista[r];
                if (item is Map<String, dynamic>) {
                  final subject = (item['subject'] as String?) ?? '';
                  final teacherName = (item['teacherName'] as String?) ?? '';
                  if (subject.isNotEmpty && teacherName.isNotEmpty) {
                    grid[r][c] = '$subject - $teacherName';
                  } else {
                    grid[r][c] = subject;
                  }
                } else if (item is String) {
                  grid[r][c] = item;
                }
              }
            }
          }
        }
        for (int r = 0; r < 8; r++) {
          for (int c = 0; c < 5; c++) {
            if (grid[r][c].contains('Klasa ${widget.klasa}')) grid[r][c] = '';
          }
        }
        teacherTimetables[uid] = grid;
      }

      // Apply new assignments and validate conflicts
      bool hasConflict = false;
      for (int r = 0; r < 8; r++) {
        for (int c = 0; c < 5; c++) {
          final teacherUid = _selectedTeacherUid[r][c];
          final subject = _selectedSubject[r][c].trim();
          if (teacherUid.isEmpty || subject.isEmpty) continue;

          if (!teacherTimetables.containsKey(teacherUid)) {
            final doc = await FirebaseFirestore.instance.collection('oraret_mesues').doc(teacherUid).get();
            List<List<String>> grid = List.generate(8, (_) => List.filled(5, ''));
            if (doc.exists) {
              final data = doc.data() ?? {};
              final tabela = data['tabela'] as Map<String, dynamic>? ?? {};
              List<String> keys = ['hene','marte','merkure','enjte','premte'];
              for (int cc = 0; cc < keys.length; cc++) {
                final k = keys[cc];
                final lista = (tabela[k] as List<dynamic>?) ?? [];
                for (int rr = 0; rr < 8; rr++) {
                  if (rr < lista.length) {
                    final item = lista[rr];
                    if (item is Map<String, dynamic>) {
                      final subject = (item['subject'] as String?) ?? '';
                      final teacherName = (item['teacherName'] as String?) ?? '';
                      if (subject.isNotEmpty && teacherName.isNotEmpty) {
                        grid[rr][cc] = '$subject - $teacherName';
                      } else {
                        grid[rr][cc] = subject;
                      }
                    } else if (item is String) {
                      grid[rr][cc] = item;
                    }
                  }
                }
              }
            }
            teacherTimetables[teacherUid] = grid;
          }

          final current = teacherTimetables[teacherUid]![r][c];
          final desired = '$subject - Klasa ${widget.klasa}';
          if (current.isNotEmpty && !current.contains('Klasa ${widget.klasa}')) {
            if (!mounted) return;
            await showDialog(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Konflikt mesuesi'),
                content: Text('Mësuesja/si ${_teachers.firstWhere((t) => t['uid'] == teacherUid, orElse: () => {'emri':''})['emri']} është caktuar tashmë në një tjetër klasë në orën ${r+1}, ${_ditet[c]}.'),
                actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK'))],
              ),
            );
            setState(() { _saving = false; });
            hasConflict = true;
            break;
          }

          teacherTimetables[teacherUid]![r][c] = desired;
        }
        if (hasConflict) break;
      }

      if (hasConflict) return;

      // If we reach here, no conflicts - NOW save to Firestore
      await FirebaseFirestore.instance
          .collection('oraret')
          .doc(widget.klasa)
          .set({
        'klasa': widget.klasa,
        'tabela': tabelaPerFirestore,
        'perditesuarMe': FieldValue.serverTimestamp(),
      });

      for (final entry in teacherTimetables.entries) {
        final uid = entry.key;
        final grid = entry.value;
        final Map<String, List<String>> tabelaForFs = {};
        List<String> keys = ['hene','marte','merkure','enjte','premte'];
        for (int c = 0; c < keys.length; c++) {
          final List<String> lst = [];
          for (int r = 0; r < 8; r++) {
            lst.add(grid[r][c]);
          }
          tabelaForFs[keys[c]] = lst;
        }
        await FirebaseFirestore.instance.collection('oraret_mesues').doc(uid).set({
          'uid': uid,
          'tabela': tabelaForFs,
          'perditesuarMe': FieldValue.serverTimestamp(),
        });
      }

      // Log the change
      await logTimetableChange(
        type: 'class',
        target: 'Klasa ${widget.klasa}',
        action: 'Përditësim',
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Orari u ruajt me sukses.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ndodhi një gabim gjatë ruajtjes.')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Orari - Klasa ${widget.klasa}'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Tabela e orarit (e redaktueshme).',
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: 800,
                          child: SingleChildScrollView(
                            child: Table(
                              key: ValueKey('admin_timetable_${_tabela.hashCode}'),
                              border: TableBorder.all(color: Colors.grey),
                              defaultColumnWidth:
                                const FlexColumnWidth(), // kolonat fleksibël
                            children: [
                              // Rreshti i parë - titujt e ditëve
                              TableRow(
                                decoration: BoxDecoration(
                                  color: Colors.grey.shade200,
                                ),
                                children: [
                                  const Padding(
                                    padding: EdgeInsets.all(8.0),
                                    child: Text(
                                      'Ora',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                  ..._ditet.map(
                                    (d) => Padding(
                                      padding: const EdgeInsets.all(8.0),
                                      child: Text(
                                        d,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              // Rreshtat për orët 1-8
                              for (int row = 0; row < 8; row++)
                                TableRow(
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.all(8.0),
                                      child: Text(
                                        'Ora ${row + 1}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w500,
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                    for (int col = 0; col < 5; col++)
                                      Padding(
                                        padding: const EdgeInsets.all(2.0),
                                        child: SizedBox(
                                          height: 48,
                                          child: Row(
                                            children: [
                                              Expanded(
                                                flex: 6,
                                                child: Autocomplete<String>(
                                                  initialValue: TextEditingValue(text: _subjectControllers[row][col].text),
                                                  optionsBuilder: (TextEditingValue textEditingValue) {
                                                    if (textEditingValue.text == '') {
                                                      return kSubjectsList;
                                                    }
                                                    return kSubjectsList.where((s) => s.toLowerCase().contains(textEditingValue.text.toLowerCase()));
                                                  },
                                                  onSelected: (selection) {
                                                    setState(() {
                                                      _selectedSubject[row][col] = selection;
                                                      _subjectControllers[row][col].text = selection;
                                                    });
                                                  },
                                                  fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
                                                    controller.text = _subjectControllers[row][col].text;
                                                    return TextField(
                                                      controller: controller,
                                                      focusNode: focusNode,
                                                      decoration: const InputDecoration(
                                                        isDense: true,
                                                        contentPadding: EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                                                        border: OutlineInputBorder(),
                                                        hintText: 'Lënda',
                                                      ),
                                                      onChanged: (v) {},
                                                    );
                                                  },
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Expanded(
                                                flex: 5,
                                                child: Autocomplete<String>(
                                                  initialValue: TextEditingValue(text: _teacherControllers[row][col].text),
                                                  optionsBuilder: (TextEditingValue textEditingValue) {
                                                    final list = _teachers.map((t) => t['emri'] ?? '').toList();
                                                    if (textEditingValue.text == '') return list;
                                                    return list.where((s) => s.toLowerCase().contains(textEditingValue.text.toLowerCase()));
                                                  },
                                                  onSelected: (selection) {
                                                    final matches = _teachers.where((t) => (t['emri'] ?? '').toLowerCase() == selection.toLowerCase()).toList();
                                                    setState(() {
                                                      _teacherControllers[row][col].text = selection;
                                                      _selectedTeacherUid[row][col] = matches.isNotEmpty ? matches.first['uid']! : '';
                                                    });
                                                  },
                                                  fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
                                                    controller.text = _teacherControllers[row][col].text;
                                                    return TextField(
                                                      controller: controller,
                                                      focusNode: focusNode,
                                                      decoration: const InputDecoration(
                                                        isDense: true,
                                                        contentPadding: EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                                                        border: OutlineInputBorder(),
                                                        hintText: 'Mësues',
                                                      ),
                                                      onChanged: (v) {},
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
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  ),  // Close Center widget for admin editor
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _saving ? null : _saveTimetable,
                      icon: _saving
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.save),
                      label: Text(_saving ? 'Duke ruajtur...' : 'Ruaj orarin'),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
    );
  }
}

/// Ekran vetëm për shikim të orarit nga mësuesit
class TeacherTimetableViewScreen extends StatelessWidget {
  final String klasa;

  const TeacherTimetableViewScreen({super.key, required this.klasa});

  @override
  Widget build(BuildContext context) {
    final List<String> ditet = const [
      'E hënë',
      'E martë',
      'E mërkurë',
      'E enjte',
      'E premte',
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text('Orari - Klasa $klasa'),
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('oraret')
            .doc(klasa)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!snapshot.hasData || !snapshot.data!.exists) {
            return const Center(
              child: Text('Orari për këtë klasë nuk është caktuar ende.'),
            );
          }

          final data = snapshot.data!.data() ?? {};
          final tabela = data['tabela'] as Map<String, dynamic>? ?? {};

          // Konvertojmë në 8x5 për paraqitje
          List<List<String>> grid =
              List.generate(8, (_) => List.filled(5, ''));
          List<String> keysDit = ['hene', 'marte', 'merkure', 'enjte', 'premte'];

          for (int col = 0; col < keysDit.length; col++) {
            final key = keysDit[col];
            final listaPerDiten = (tabela[key] as List<dynamic>?) ?? [];
            for (int row = 0; row < 8; row++) {
              if (row < listaPerDiten.length) {
                final item = listaPerDiten[row];
                if (item is Map<String, dynamic>) {
                  final subject = (item['subject'] as String?) ?? '';
                  final teacherName = (item['teacherName'] as String?) ?? '';
                  grid[row][col] = teacherName.isEmpty ? subject : '$subject - $teacherName';
                } else if (item is String) {
                  grid[row][col] = item;
                } else {
                  grid[row][col] = '';
                }
              }
            }
          }

          return Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Orari i klasës, vetëm për shikim.',
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: 800,
                        child: SingleChildScrollView(
                          child: Table(
                          border: TableBorder.all(color: Colors.grey),
                          defaultColumnWidth: const FlexColumnWidth(),
                          children: [
                            TableRow(
                              decoration: BoxDecoration(
                                color: Colors.grey.shade200,
                              ),
                              children: [
                                const Padding(
                                  padding: EdgeInsets.all(8.0),
                                  child: Text(
                                    'Ora',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                                ...ditet.map(
                                  (d) => Padding(
                                    padding: const EdgeInsets.all(8.0),
                                    child: Text(
                                      d,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            for (int row = 0; row < 8; row++)
                              TableRow(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.all(8.0),
                                    child: Text(
                                      'Ora ${row + 1}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w500,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                  for (int col = 0; col < 5; col++)
                                    Padding(
                                      padding: const EdgeInsets.all(8.0),
                                      child: Text(
                                        grid[row][col].isEmpty
                                            ? '-'
                                            : grid[row][col],
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                ],
                              ),
                          ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Lista e mësuesve për të menaxhuar oraret e tyre (admin)
class TeacherTimetablesListScreen extends StatelessWidget {
  const TeacherTimetablesListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Orari i mësuesve'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Zgjidh një mësues për të menaxhuar orarin personal:',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection('users')
                    .orderBy('emri')
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(child: Text('Gabim: ${snapshot.error}'));
                  }
                  if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                    return const Center(
                      child: Text('Nuk ka ende përdorues të regjistruar.'),
                    );
                  }

                  final allDocs = snapshot.data!.docs;
                  const adminEmail = 'donikaujka2012@gmail.com';

                  // Filtrimi në kod: heqim adminin, marrim vetëm mesuesit
                  final docs = allDocs.where((doc) {
                    final data = doc.data();
                    final email = (data['email'] as String? ?? '').toLowerCase();
                    final roli = (data['roli'] as String?) ?? 'mesues';
                    if (email == adminEmail) return false;
                    return roli == 'mesues';
                  }).toList();

                  if (docs.isEmpty) {
                    return const Center(
                      child: Text('Nuk ka mësues të regjistruar.'),
                    );
                  }

                  return ListView.separated(
                    itemCount: docs.length,
                    separatorBuilder: (context, index) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final doc = docs[index];
                      final data = doc.data();
                      final emri = data['emri'] as String? ?? 'Pa emër';
                      final email = data['email'] as String? ?? '';
                      final uid = doc.id;

                      return ListTile(
                        leading: CircleAvatar(
                          child: Text(
                            emri.isNotEmpty ? emri[0].toUpperCase() : '?',
                          ),
                        ),
                        title: Text(emri),
                        subtitle: Text(email),
                        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => AdminTeacherTimetableEditorScreen(
                                uidMesuesit: uid,
                                emerMesuesi: emri,
                              ),
                            ),
                          );
                        },
                      );
                    },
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

/// Ekrani ku administratori menaxhon orarin personal të një mësuesi
class AdminTeacherTimetableEditorScreen extends StatefulWidget {
  final String uidMesuesit;
  final String emerMesuesi;

  const AdminTeacherTimetableEditorScreen({
    super.key,
    required this.uidMesuesit,
    required this.emerMesuesi,
  });

  @override
  State<AdminTeacherTimetableEditorScreen> createState() =>
      _AdminTeacherTimetableEditorScreenState();
}

class _AdminTeacherTimetableEditorScreenState
    extends State<AdminTeacherTimetableEditorScreen> {
  late List<List<String>> _tabela;
  bool _loading = true;
  bool _saving = false;

  final List<String> _ditet = const [
    'E hënë',
    'E martë',
    'E mërkurë',
    'E enjte',
    'E premte',
  ];

  // Editor state: per-cell selections and controllers
  late List<List<String>> _selectedSubject;
  late List<List<String>> _selectedClass;
  late List<List<TextEditingController>> _subjectControllers;
  late List<List<TextEditingController>> _classControllers;
  List<String> _classes = [];
  int _weeklyHours = 0;

  @override
  void initState() {
    super.initState();
    _tabela = List.generate(8, (_) => List.filled(5, '', growable: true), growable: true);
    _selectedSubject = List.generate(8, (_) => List.filled(5, ''), growable: true);
    _selectedClass = List.generate(8, (_) => List.filled(5, ''), growable: true);
    _subjectControllers = List.generate(8, (_) => List.generate(5, (_) => TextEditingController()), growable: true);
    _classControllers = List.generate(8, (_) => List.generate(5, (_) => TextEditingController()), growable: true);
    _init();
  }

  Future<void> _init() async {
    await _loadClasses();
    await _loadTimetable();
    _computeWeeklyHours();
  }

  Future<void> _loadClasses() async {
    try {
      final snap = await FirebaseFirestore.instance.collection('oraret').get();
      final list = <String>[];
      for (final doc in snap.docs) {
        list.add(doc.id);
      }
      if (mounted) setState(() { _classes = list; });
    } catch (_) {
      // ignore
    }
  }

  Future<void> _loadTimetable() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('oraret_mesues')
          .doc(widget.uidMesuesit)
          .get();

      if (doc.exists) {
        final data = doc.data() ?? {};
        final tabela = data['tabela'] as Map<String, dynamic>? ?? {};

        // Krijo array të ri growable
        List<List<String>> newTabela = [];
        for (int i = 0; i < 8; i++) {
          List<String> row = [];
          for (int j = 0; j < 5; j++) {
            row.add('');
          }
          newTabela.add(row);
        }

        List<String> keysDit = ['hene', 'marte', 'merkure', 'enjte', 'premte'];

        for (int col = 0; col < keysDit.length; col++) {
          final key = keysDit[col];
          final listaPerDiten = (tabela[key] as List<dynamic>?) ?? [];
          for (int row = 0; row < 8; row++) {
            if (row < listaPerDiten.length) {
              final raw = listaPerDiten[row];
              if (raw is Map<String, dynamic>) {
                final subject = (raw['subject'] as String?) ?? '';
                final klas = (raw['klasa'] as String?) ?? '';
                final klasName = (raw['klasaName'] as String?) ?? klas;
                _selectedSubject[row][col] = _matchSubject(subject);
                _selectedClass[row][col] = klas;
                _subjectControllers[row][col].text = _selectedSubject[row][col];
                _classControllers[row][col].text = klasName;
                newTabela[row][col] = klasName.isEmpty ? subject : '$subject - Klasa $klasName';
              } else if (raw is String) {
                newTabela[row][col] = raw;
                if (raw.contains(' - ')) {
                  final parts = raw.split(' - ');
                  _selectedSubject[row][col] = _matchSubject(parts[0]);
                  _subjectControllers[row][col].text = _selectedSubject[row][col];
                  final rest = parts.sublist(1).join(' - ').trim();
                  // try to parse 'Klasa X' pattern
                  final klasMatch = RegExp(r'Klasa\s*(.+)', caseSensitive: false).firstMatch(rest);
                  final klasName = klasMatch != null ? klasMatch.group(1) ?? rest : rest;
                  _selectedClass[row][col] = klasName;
                  _classControllers[row][col].text = klasName;
                }
              }
            }
          }
        }

        setState(() {
          _tabela = newTabela;
        });
      }
    } catch (e) {
      appendDebugLog('Error loading timetable (TeacherTimetableEditor): $e');
      debugPrint('✗ Error loading timetable (TeacherTimetableEditor): $e');
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  void _computeWeeklyHours() {
    int cnt = 0;
    for (int r = 0; r < 8; r++) {
      for (int c = 0; c < 5; c++) {
        if ((_selectedSubject[r][c]).trim().isNotEmpty) cnt++;
      }
    }
    if (mounted) setState(() { _weeklyHours = cnt; });
  }

  

  Future<void> _saveTimetable() async {
    setState(() {
      _saving = true;
    });

    List<String> keysDit = ['hene', 'marte', 'merkure', 'enjte', 'premte'];
    final Map<String, List<dynamic>> tabelaPerFirestore = {};

    // Build teacher timetable as structured maps
    for (int col = 0; col < keysDit.length; col++) {
      final key = keysDit[col];
      final List<dynamic> listaPerDiten = [];
      for (int row = 0; row < 8; row++) {
        final subject = _selectedSubject[row][col].trim();
        final klas = _selectedClass[row][col].trim();
        if (subject.isEmpty) {
          listaPerDiten.add('');
        } else {
          listaPerDiten.add({
            'subject': subject,
            'klasa': klas,
            'klasaName': klas,
          });
        }
      }
      tabelaPerFirestore[key] = listaPerDiten;
    }

    try {
      // First, fetch all class timetables to prepare synchronization and conflict checks
      // FETCH FROM SERVER TO ENSURE LATEST DATA
      final classDocs = await FirebaseFirestore.instance.collection('oraret').get(const GetOptions(source: Source.server));
      final Map<String, List<List<dynamic>>> classTables = {};
      for (final d in classDocs.docs) {
        final data = d.data();
        final tabela = data['tabela'] as Map<String, dynamic>? ?? {};
        List<List<dynamic>> grid = List.generate(8, (_) => List.filled(5, ''));
        final List<String> keys = ['hene','marte','merkure','enjte','premte'];
        for (int c = 0; c < keys.length; c++) {
          final k = keys[c];
          final lista = (tabela[k] as List<dynamic>?) ?? [];
          for (int r = 0; r < 8; r++) {
            if (r < lista.length) grid[r][c] = lista[r];
          }
        }
        classTables[d.id] = grid;
      }

      // Clear previous assignments by this teacher across classes
      for (final entry in classTables.entries) {
        final grid = entry.value;
        for (int r = 0; r < 8; r++) {
          for (int c = 0; c < 5; c++) {
            final cell = grid[r][c];
            if (cell is Map<String, dynamic>) {
              final tUid = (cell['teacherUid'] as String?) ?? '';
              if (tUid == widget.uidMesuesit) grid[r][c] = '';
            } else if (cell is String) {
              // legacy string format may include 'Klasa' info only on class timetable; skip
            }
          }
        }
      }

      // Apply new assignments from teacher editor and check conflicts
      bool hasConflict = false;
      for (int r = 0; r < 8; r++) {
        for (int c = 0; c < 5; c++) {
          final subject = _selectedSubject[r][c].trim();
          final klas = _selectedClass[r][c].trim();
          if (subject.isEmpty || klas.isEmpty) continue;

          if (!classTables.containsKey(klas)) {
            // unknown class, skip
            continue;
          }

          final current = classTables[klas]![r][c];
          if (current is Map<String, dynamic>) {
            final otherUid = (current['teacherUid'] as String?) ?? '';
            if (otherUid.isNotEmpty && otherUid != widget.uidMesuesit) {
              if (!mounted) return;
              await showDialog(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Konflikt orari'),
                  content: Text('Klasa $klas është tashmë e caktuar për një tjetër mësues në orën ${r+1}, ${_ditet[c]}.'),
                  actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK'))],
                ),
              );
              setState(() { _saving = false; });
              hasConflict = true;
              break;
            }
          }

          // assign
          classTables[klas]![r][c] = {
            'subject': subject,
            'teacherUid': widget.uidMesuesit,
            'teacherName': widget.emerMesuesi,
          };
        }
        if (hasConflict) break;
      }

      if (hasConflict) return;

      // Persist teacher timetable
      await FirebaseFirestore.instance
          .collection('oraret_mesues')
          .doc(widget.uidMesuesit)
          .set({
        'uidMesuesit': widget.uidMesuesit,
        'emerMesuesi': widget.emerMesuesi,
        'tabela': tabelaPerFirestore,
        'perditesuarMe': FieldValue.serverTimestamp(),
      });

      // Persist updated class timetables
      for (final entry in classTables.entries) {
        final cls = entry.key;
        final grid = entry.value;
        final Map<String, List<dynamic>> tabelaForFs = {};
        final List<String> keys = ['hene','marte','merkure','enjte','premte'];
        for (int c = 0; c < keys.length; c++) {
          final List<dynamic> lst = [];
          for (int r = 0; r < 8; r++) {
            lst.add(grid[r][c]);
          }
          tabelaForFs[keys[c]] = lst;
        }
        await FirebaseFirestore.instance.collection('oraret').doc(cls).set({
          'klasa': cls,
          'tabela': tabelaForFs,
          'perditesuarMe': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      // Log the change
      await logTimetableChange(
        type: 'teacher',
        target: widget.emerMesuesi,
        action: 'Përditësim',
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Orari u ruajt me sukses.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ndodhi një gabim gjatë ruajtjes.')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Orari - ${widget.emerMesuesi}'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Orari personal i mësuesit.'),
                      Text('Oret javore: $_weeklyHours'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: 800,
                          child: SingleChildScrollView(
                            child: Table(
                              key: ValueKey('teacher_timetable_${_tabela.hashCode}'),
                              border: TableBorder.all(color: Colors.grey),
                              defaultColumnWidth: const FlexColumnWidth(),
                            children: [
                              TableRow(
                                decoration: BoxDecoration(
                                  color: Colors.grey.shade200,
                                ),
                                children: [
                                  const Padding(
                                    padding: EdgeInsets.all(8.0),
                                    child: Text(
                                      'Ora',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                  ..._ditet.map(
                                    (d) => Padding(
                                      padding: const EdgeInsets.all(8.0),
                                      child: Text(
                                        d,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              for (int row = 0; row < 8; row++)
                                TableRow(
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.all(8.0),
                                      child: Text(
                                        'Ora ${row + 1}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w500,
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                    for (int col = 0; col < 5; col++)
                                      Padding(
                                        padding: const EdgeInsets.all(4.0),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              flex: 6,
                                              child: Autocomplete<String>(
                                                initialValue: TextEditingValue(text: _subjectControllers[row][col].text),
                                                optionsBuilder: (TextEditingValue textEditingValue) {
                                                  if (textEditingValue.text == '') return kSubjectsList;
                                                  return kSubjectsList.where((s) => s.toLowerCase().contains(textEditingValue.text.toLowerCase()));
                                                },
                                                onSelected: (selection) {
                                                  setState(() {
                                                    _subjectControllers[row][col].text = selection;
                                                    _selectedSubject[row][col] = selection;
                                                    _computeWeeklyHours();
                                                  });
                                                },
                                                fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
                                                  controller.text = _subjectControllers[row][col].text;
                                                  return TextField(
                                                    controller: controller,
                                                    focusNode: focusNode,
                                                    decoration: const InputDecoration(
                                                      isDense: true,
                                                      contentPadding: EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                                                      border: OutlineInputBorder(),
                                                      hintText: 'Lënda',
                                                    ),
                                                    onChanged: (v) {},
                                                  );
                                                },
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              flex: 5,
                                              child: Autocomplete<String>(
                                                initialValue: TextEditingValue(text: _classControllers[row][col].text),
                                                optionsBuilder: (TextEditingValue textEditingValue) {
                                                  if (_classes.isEmpty) return const <String>[];
                                                  if (textEditingValue.text == '') return _classes;
                                                  return _classes.where((s) => s.toLowerCase().contains(textEditingValue.text.toLowerCase()));
                                                },
                                                onSelected: (selection) {
                                                  setState(() {
                                                    _classControllers[row][col].text = selection;
                                                    _selectedClass[row][col] = selection;
                                                  });
                                                },
                                                fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
                                                  controller.text = _classControllers[row][col].text;
                                                  return TextField(
                                                    controller: controller,
                                                    focusNode: focusNode,
                                                    decoration: const InputDecoration(
                                                      isDense: true,
                                                      contentPadding: EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                                                      border: OutlineInputBorder(),
                                                      hintText: 'Klasa',
                                                    ),
                                                    onChanged: (v) {},
                                                  );
                                                },
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _saving ? null : _saveTimetable,
                      icon: _saving
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.save),
                      label: Text(_saving ? 'Duke ruajtur...' : 'Ruaj orarin'),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
    );
  }
}

/// Ekrani për zgjedhjen e klasës dhe menaxhimin e listave emërore (për administratorin)
class ManageClassListsScreen extends StatelessWidget {
  const ManageClassListsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final klasat = const [
      '10A',
      '10B',
      '11A',
      '11B',
      '12A',
      '12B',
      '13A',
      '13B',
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Shiko / menaxho listat emerore'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Zgjidh një klasë për të menaxhuar listën emërore:',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView.separated(
                itemCount: klasat.length,
                separatorBuilder: (context, i) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final klasa = klasat[index];
                  return FilledButton.tonal(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              AdminClassListEditorScreen(klasa: klasa),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 8,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Klasa $klasa',
                            style: const TextStyle(fontSize: 16),
                          ),
                          const Icon(Icons.arrow_forward_ios, size: 16),
                        ],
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

/// Ekrani ku administratori menaxhon listën emërore të një klase
class AdminClassListEditorScreen extends StatefulWidget {
  final String klasa;

  const AdminClassListEditorScreen({super.key, required this.klasa});

  @override
  State<AdminClassListEditorScreen> createState() =>
      _AdminClassListEditorScreenState();
}

class _AdminClassListEditorScreenState
    extends State<AdminClassListEditorScreen> {
  final TextEditingController _emerController = TextEditingController();
  List<Map<String, dynamic>> _nxenesit = [];
  String _selectedGjinia = 'M';
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadList();
  }

  @override
  void dispose() {
    _emerController.dispose();
    super.dispose();
  }

  Future<void> _loadList() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('listat_emerore')
          .doc(widget.klasa)
          .get();

      if (doc.exists) {
        final data = doc.data() ?? {};
        final lista = (data['nxenesit'] as List<dynamic>?) ?? [];
        
        final nxenesit = <Map<String, dynamic>>[];
        for (final item in lista) {
          if (item is Map<String, dynamic>) {
            nxenesit.add(item);
          } else if (item is String) {
            // Konvertoji të dhënat e vjetra (stringje) në objekte të reja
            nxenesit.add({
              'emer': item,
              'gjinia': 'M',
              'mungesat': [],
            });
          }
        }
        
        nxenesit.sort((a, b) => (a['emer'] as String? ?? '').toLowerCase().compareTo((b['emer'] as String? ?? '').toLowerCase()));
        setState(() {
          _nxenesit = nxenesit;
        });
      }
    } catch (_) {
      // Në rast gabimi, lista mbetet bosh
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _saveList() async {
    setState(() {
      _saving = true;
    });

    try {
      await FirebaseFirestore.instance
          .collection('listat_emerore')
          .doc(widget.klasa)
          .set({
        'klasa': widget.klasa,
        'nxenesit': _nxenesit,
        'perditesuarMe': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lista u ruajt me sukses.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ndodhi një gabim gjatë ruajtjes.')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  Future<void> _shtoNxenes() async {
    final emer = _emerController.text.trim();
    if (emer.isEmpty) return;

    setState(() {
      _nxenesit.add({
        'emer': emer,
        'gjinia': _selectedGjinia,
        'mungesat': [],
      });
      _nxenesit.sort((a, b) => (a['emer'] as String? ?? '').toLowerCase().compareTo((b['emer'] as String? ?? '').toLowerCase()));
      _emerController.clear();
      _selectedGjinia = 'M';
    });

    await _saveList();
  }

  Future<void> _fshiNxenes(int index) async {
    setState(() {
      _nxenesit.removeAt(index);
    });

    await _saveList();
  }

  Future<void> _confirmDelete(int index) async {
    final emer = _nxenesit[index]['emer'] as String? ?? '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Konfirmo fshirjen'),
          content: Text('A jeni i sigurt që dëshironi të fshini "$emer"?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Anullo'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Fshi'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await _fshiNxenes(index);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Lista emerore - Klasa ${widget.klasa}'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Shtoni ose hiqni nxënës nga lista e kësaj klase.',
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _emerController,
                          decoration: const InputDecoration(
                            labelText: 'Emri dhe mbiemri i nxënësit',
                            border: OutlineInputBorder(),
                          ),
                          onSubmitted: (_) => _shtoNxenes(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      DropdownButton<String>(
                        value: _selectedGjinia,
                        items: const [
                          DropdownMenuItem(value: 'M', child: Text('Mashkull')),
                          DropdownMenuItem(value: 'F', child: Text('Femër')),
                        ],
                        onChanged: (value) {
                          setState(() {
                            _selectedGjinia = value ?? 'M';
                          });
                        },
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        onPressed: _saving ? null : _shtoNxenes,
                        icon: const Icon(Icons.add),
                        tooltip: 'Shto në listë',
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: _nxenesit.isEmpty
                        ? const Center(
                            child: Text('Nuk ka ende nxënës në këtë klasë.'),
                          )
                        : ListView.separated(
                            itemCount: _nxenesit.length,
                            separatorBuilder: (context, index) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final nxenes = _nxenesit[index];
                              final emer = nxenes['emer'] as String? ?? '';
                              final gjinia = nxenes['gjinia'] as String? ?? 'M';
                              final mungesat = (nxenes['mungesat'] as List<dynamic>?) ?? [];
                              
                              return ListTile(
                                leading: CircleAvatar(
                                  child: Text(
                                    emer.isNotEmpty
                                        ? emer[0].toUpperCase()
                                        : '?',
                                  ),
                                ),
                                title: Text(emer),
                                subtitle: Text('Gjinia: ${gjinia == 'M' ? 'Mashkull' : 'Femër'} | Mungesat: ${mungesat.length}'),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete, color: Colors.red),
                                  tooltip: 'Fshi nxënësin',
                                  onPressed: _saving ? null : () => _confirmDelete(index),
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

/// Ekrani që shfaq për mësuesit orarin dhe listën emërore të një klase
class TeacherClassDetailsScreen extends StatelessWidget {
  final String klasa;

  const TeacherClassDetailsScreen({super.key, required this.klasa});

  Future<void> _assignCaretaker(BuildContext context) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      // Kontrollo nëse ky përvojtar është drejtor
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();

      final userRole = userDoc.data()?['roli'] as String? ?? 'mesues';
      const adminEmail = 'donikaujka2012@gmail.com';

      final isAdmin = userRole == 'admin' || user.email?.toLowerCase() == adminEmail.toLowerCase();

      if (!isAdmin) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Vetëm drejtuesi mund ta bëjë këtë.')),
          );
        }
        return;
      }

      // Hap dialog për zgjedhjen e mësuesit
      if (context.mounted) {
        _showAssignCaretakerDialog(context);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gabim: $e')),
        );
      }
    }
  }

  void _showAssignCaretakerDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Cakto përgjegjes për klasën'),
          content: SizedBox(
            width: 400,
            height: 300,
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('users')
                  .where('roli', isEqualTo: 'mesues')
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return const Center(child: Text('Nuk ka mësues.'));
                }

                final mesuesit = snapshot.data!.docs;

                return ListView.builder(
                  itemCount: mesuesit.length,
                  itemBuilder: (context, index) {
                    final mesues = mesuesit[index];
                    final emer = mesues.data()['emri'] as String? ?? 'I panjohur';
                    final uid = mesues.id;

                    return ListTile(
                      title: Text(emer),
                      onTap: () async {
                        try {
                          // Përditëso klasën me përgjegjesin e ri
                          await FirebaseFirestore.instance
                              .collection('klasa')
                              .doc(klasa)
                              .set({
                            'emri': klasa,
                            'pergjegjesUid': uid,
                            'pergjegjesEmri': emer,
                          }, SetOptions(merge: true));

                          // Përditëso përdoruesin për të caktuar klasën
                          await FirebaseFirestore.instance
                              .collection('users')
                              .doc(uid)
                              .update({'klasaKujdestare': klasa});

                          if (context.mounted) {
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content:
                                    Text('$emer u caktua si përgjegjes për $klasa.'),
                              ),
                            );
                          }
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Gabim: $e')),
                            );
                          }
                        }
                      },
                    );
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Mbyll'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text('Klasa $klasa'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Lista emerore'),
              Tab(text: 'Orari'),
              Tab(text: 'Senatori'),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.person_add),
              tooltip: 'Cakto përgjegjes',
              onPressed: () => _assignCaretaker(context),
            ),
          ],
        ),
        body: TabBarView(
          children: [
            TeacherClassStudentsView(klasa: klasa),
            TeacherClassTimetableView(klasa: klasa),
            AdminClassSenatorView(klasa: klasa),
          ],
        ),
      ),
    );
  }
}

/// Vetëm shfaqja e listës emërore për një klasë (për mësuesit dhe drejtuesit)
class TeacherClassStudentsView extends StatefulWidget {
  final String klasa;

  const TeacherClassStudentsView({super.key, required this.klasa});

  @override
  State<TeacherClassStudentsView> createState() =>
      _TeacherClassStudentsViewState();
}

class _TeacherClassStudentsViewState extends State<TeacherClassStudentsView> {
  void _showAbsences(BuildContext context, String emer, List<dynamic> mungesat) {
    final mungesatList = <Map<String, dynamic>>[];
    for (final item in mungesat) {
      if (item is Map<String, dynamic>) {
        mungesatList.add(item);
      } else if (item is Map) {
        mungesatList.add(Map<String, dynamic>.from(item));
      }
    }
    
    // Separate absences by reason
    final mungesatMeArsye = <Map<String, dynamic>>[];
    final mungesatPaArsye = <Map<String, dynamic>>[];
    
    for (final mungesa in mungesatList) {
      final arsyeja = (mungesa['arsyeja'] as String?)?.trim() ?? '';
      if (arsyeja == 'Pa arsye' || arsyeja.isEmpty) {
        mungesatPaArsye.add(mungesa);
      } else {
        mungesatMeArsye.add(mungesa);
      }
    }
    
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('Mungesat e $emer'),
          content: SizedBox(
            width: 400,
            child: mungesatMeArsye.isEmpty && mungesatPaArsye.isEmpty
                ? const Center(child: Text('Nuk ka mungesat.'))
                : SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Section: Mungesat me arsye
                        if (mungesatMeArsye.isNotEmpty) ...[
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              'Mungesat me arsye',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: Colors.blue,
                              ),
                            ),
                          ),
                          ...mungesatMeArsye.map((mungesa) {
                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Data: ${mungesa['data'] ?? 'N/A'}'),
                                    const SizedBox(height: 4),
                                    Text('Orët: ${mungesa['oret'] ?? 'N/A'}'),
                                    const SizedBox(height: 4),
                                    Text('Arsyeja: ${mungesa['arsyeja'] ?? 'N/A'}'),
                                  ],
                                ),
                              ),
                            );
                          }),
                        ],
                        
                        // Section: Mungesat pa arsye
                        if (mungesatPaArsye.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              'Mungesat pa arsye',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: Colors.orange,
                              ),
                            ),
                          ),
                          ...mungesatPaArsye.map((mungesa) {
                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Data: ${mungesa['data'] ?? 'N/A'}'),
                                    const SizedBox(height: 4),
                                    Text('Orët: ${mungesa['oret'] ?? 'N/A'}'),
                                  ],
                                ),
                              ),
                            );
                          }),
                        ],
                      ],
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Mbyll'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('listat_emerore')
          .doc(widget.klasa)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final data = snapshot.data?.data() ?? {};
        final listaRaw = (data['nxenesit'] as List<dynamic>?) ?? [];
        
        // Konvertoji listën në Map objektesh
        final lista = <Map<String, dynamic>>[];
        for (final item in listaRaw) {
          if (item is Map<String, dynamic>) {
            lista.add(item);
          } else if (item is Map) {
            lista.add(Map<String, dynamic>.from(item));
          }
        }

        final sortedLista = [...lista]
          ..sort(
            (a, b) => (a['emer'] as String? ?? '')
                .toLowerCase()
                .compareTo((b['emer'] as String? ?? '').toLowerCase()),
          );

        if (sortedLista.isEmpty) {
          return const Center(
            child: Text('Nuk ka ende nxënës në këtë listë.'),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: sortedLista.length,
          separatorBuilder: (context, index) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final student = sortedLista[index];
            final emer = student['emer'] as String? ?? '';
            final mungesat = (student['mungesat'] as List<dynamic>?) ?? [];

            return ListTile(
              leading: CircleAvatar(
                child: Text(
                  emer.isNotEmpty ? emer[0].toUpperCase() : '?',
                ),
              ),
              title: Text(emer),
              subtitle: Text('Mungesat: ${mungesat.length}'),
              trailing: FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                future: FirebaseFirestore.instance
                    .collection('users')
                    .doc(FirebaseAuth.instance.currentUser?.uid)
                    .get(),
                builder: (context, userSnapshot) {
                  if (!userSnapshot.hasData) {
                    return const SizedBox.shrink();
                  }

                  final currentUser = FirebaseAuth.instance.currentUser;
                  const adminEmail = 'donikaujka2012@gmail.com';
                  final isAdmin = currentUser?.email?.toLowerCase() == adminEmail.toLowerCase();

                  // Only show view button for admins in the "Klasat:" section
                  if (isAdmin) {
                    return IconButton(
                      icon: const Icon(Icons.description, color: Colors.blue),
                      tooltip: 'Shiko mungesat',
                      onPressed: () {
                        _showAbsences(context, emer, mungesat);
                      },
                    );
                  }

                  return const SizedBox.shrink();
                },
              ),
            );
          },
        );
      },
    );
  }
}

/// Admin view for displaying and managing class senator (read-only for others)
class AdminClassSenatorView extends StatelessWidget {
  final String klasa;

  const AdminClassSenatorView({super.key, required this.klasa});

  @override
  Widget build(BuildContext context) {
    final currentUser = FirebaseAuth.instance.currentUser;
    const adminEmail = 'donikaujka2012@gmail.com';
    final isAdmin = currentUser?.email?.toLowerCase() == adminEmail.toLowerCase();

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('listat_emerore')
          .doc(klasa)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final data = snapshot.data?.data() ?? {};
        final senatori = (data['senator'] as String?) ?? '';

        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Senatori i klasës',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.indigo,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (senatori.isEmpty)
                        const Text(
                          'Asnjë senatori i zgjedhur ende',
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.grey,
                            fontStyle: FontStyle.italic,
                          ),
                        )
                      else
                        Row(
                          children: [
                            CircleAvatar(
                              child: Text(
                                senatori.isNotEmpty
                                    ? senatori[0].toUpperCase()
                                    : '?',
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              senatori,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              if (!isAdmin) ...[
                const SizedBox(height: 24),
                Center(
                  child: Text(
                    'Vetëm mesuesit kujdestar mund të menaxhojnë senatorin',
                    style: TextStyle(
                      color: Colors.grey[600],
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Vetëm shfaqja e orarit për një klasë (brenda skedës "Orari" për mësuesit)
class TeacherClassTimetableView extends StatelessWidget {
  final String klasa;

  const TeacherClassTimetableView({super.key, required this.klasa});

  @override
  Widget build(BuildContext context) {
    final List<String> ditet = const [
      'E hënë',
      'E martë',
      'E mërkurë',
      'E enjte',
      'E premte',
    ];

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('oraret')
          .doc(klasa)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (!snapshot.hasData || !snapshot.data!.exists) {
          return const Center(
            child: Text('Orari për këtë klasë nuk është caktuar ende.'),
          );
        }

        final data = snapshot.data!.data() ?? {};
        final tabela = data['tabela'] as Map<String, dynamic>? ?? {};

        // Konvertojmë në 8x5 për paraqitje
        List<List<String>> grid =
            List.generate(8, (_) => List.filled(5, ''));
        List<String> keysDit = ['hene', 'marte', 'merkure', 'enjte', 'premte'];

        for (int col = 0; col < keysDit.length; col++) {
          final key = keysDit[col];
          final listaPerDiten = (tabela[key] as List<dynamic>?) ?? [];
          for (int row = 0; row < 8; row++) {
            if (row < listaPerDiten.length) {
              final item = listaPerDiten[row];
              if (item is Map<String, dynamic>) {
                final subject = (item['subject'] as String?) ?? '';
                final teacherName = (item['teacherName'] as String?) ?? '';
                grid[row][col] = teacherName.isEmpty ? subject : '$subject - $teacherName';
              } else if (item is String) {
                grid[row][col] = item;
              } else {
                grid[row][col] = '';
              }
            }
          }
        }

        return Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Orari i klasës, vetëm për shikim.',
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: 800,
                      child: SingleChildScrollView(
                        child: Table(
                          border: TableBorder.all(color: Colors.grey),
                          defaultColumnWidth: const FlexColumnWidth(),
                          children: [
                            TableRow(
                              decoration: BoxDecoration(
                                color: Colors.grey.shade200,
                              ),
                              children: [
                                const Padding(
                                  padding: EdgeInsets.all(8.0),
                                  child: Text(
                                    'Ora',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                                ...ditet.map(
                                  (d) => Padding(
                                    padding: const EdgeInsets.all(8.0),
                                    child: Text(
                                      d,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            for (int row = 0; row < 8; row++)
                              TableRow(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.all(8.0),
                                    child: Text(
                                      'Ora ${row + 1}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w500,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                  for (int col = 0; col < 5; col++)
                                    Padding(
                                      padding: const EdgeInsets.all(8.0),
                                      child: Text(
                                        grid[row][col].isEmpty
                                            ? '-'
                                            : grid[row][col],
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Orari personal i mësuesit (lexohet nga llogaria e tij)
class TeacherPersonalTimetableScreen extends StatelessWidget {
  final String uidMesuesit;

  const TeacherPersonalTimetableScreen({super.key, required this.uidMesuesit});

  @override
  Widget build(BuildContext context) {
    final List<String> ditet = const [
      'E hënë',
      'E martë',
      'E mërkurë',
      'E enjte',
      'E premte',
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Orari im'),
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('oraret_mesues')
            .doc(uidMesuesit)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!snapshot.hasData || !snapshot.data!.exists) {
            return const Center(
              child: Text('Orari juaj personal nuk është caktuar ende.'),
            );
          }

          final data = snapshot.data!.data() ?? {};
          final tabela = data['tabela'] as Map<String, dynamic>? ?? {};

          List<List<String>> grid =
              List.generate(8, (_) => List.filled(5, ''));
          List<String> keysDit = ['hene', 'marte', 'merkure', 'enjte', 'premte'];

          for (int col = 0; col < keysDit.length; col++) {
            final key = keysDit[col];
            final listaPerDiten = (tabela[key] as List<dynamic>?) ?? [];
            for (int row = 0; row < 8; row++) {
              if (row < listaPerDiten.length) {
                final item = listaPerDiten[row];
                if (item is Map<String, dynamic>) {
                  final subject = (item['subject'] as String?) ?? '';
                  final klasaName = (item['klasaName'] as String?) ?? '';
                  grid[row][col] = klasaName.isEmpty ? subject : '$subject - Klasa $klasaName';
                } else if (item is String) {
                  grid[row][col] = item;
                } else {
                  grid[row][col] = '';
                }
              }
            }
          }

          return ResponsiveSize.isDesktop(context)
              ? Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.blue.shade50,
                        Colors.indigo.shade50,
                      ],
                    ),
                  ),
                  child: Center(
                    child: SingleChildScrollView(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            const Text(
                              'Orari juaj personal.',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 20),
                            Center(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: SizedBox(
                                  width: 800,
                                  child: SingleChildScrollView(
                                    child: Table(
                                      border: TableBorder.all(color: Colors.grey),
                                      defaultColumnWidth: const FlexColumnWidth(),
                                      children: [
                            TableRow(
                              decoration: BoxDecoration(
                                color: Colors.grey.shade200,
                              ),
                              children: [
                                const Padding(
                                  padding: EdgeInsets.all(8.0),
                                  child: Text(
                                    'Ora',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                                ...ditet.map(
                                  (d) => Padding(
                                    padding: const EdgeInsets.all(8.0),
                                    child: Text(
                                      d,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            for (int row = 0; row < 8; row++)
                              TableRow(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.all(8.0),
                                    child: Text(
                                      'Ora ${row + 1}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w500,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                  for (int col = 0; col < 5; col++)
                                    Padding(
                                      padding: const EdgeInsets.all(8.0),
                                      child: Text(
                                        grid[row][col].isEmpty
                                            ? '-'
                                            : grid[row][col],
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const Text(
                        'Orari juaj personal.',
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: Center(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: SizedBox(
                              width: 800,
                              child: SingleChildScrollView(
                                child: Table(
                                  border: TableBorder.all(color: Colors.grey),
                                  defaultColumnWidth: const FlexColumnWidth(),
                                  children: [
                                    TableRow(
                                      decoration: BoxDecoration(
                                        color: Colors.grey.shade200,
                                      ),
                                      children: [
                                        const Padding(
                                          padding: EdgeInsets.all(8.0),
                                          child: Text(
                                            'Ora',
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                            ),
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                        ...ditet.map(
                                          (d) => Padding(
                                            padding: const EdgeInsets.all(8.0),
                                            child: Text(
                                              d,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                              ),
                                              textAlign: TextAlign.center,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    for (int row = 0; row < 8; row++)
                                      TableRow(
                                        children: [
                                          Padding(
                                            padding: const EdgeInsets.all(8.0),
                                            child: Text(
                                              'Ora ${row + 1}',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w500,
                                              ),
                                              textAlign: TextAlign.center,
                                            ),
                                          ),
                                          for (int col = 0; col < 5; col++)
                                            Padding(
                                              padding: const EdgeInsets.all(8.0),
                                              child: Text(
                                                grid[row][col].isEmpty
                                                    ? '-'
                                                    : grid[row][col],
                                                textAlign: TextAlign.center,
                                              ),
                                            ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
        },
      ),
    );
  }
}

class _NotificationsBoard extends StatelessWidget {
  final String uidMesuesit;

  const _NotificationsBoard({required this.uidMesuesit});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('notifications')
          .orderBy('krijuarMe', descending: true)
          .limit(50)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return const Center(
            child: Text('Nuk ka ende lajmerime.'),
          );
        }

        final docs = snapshot.data!.docs.where((doc) {
          final data = doc.data();
          final perTeGjithe = (data['perTeGjithe'] as bool?) ?? false;
          final marresit =
              (data['marresit'] as List<dynamic>?)?.cast<String>() ?? [];
          return perTeGjithe || marresit.contains(uidMesuesit);
        }).toList();

        if (docs.isEmpty) {
          return const Center(
            child: Text('Nuk ka lajmerime për ju.'),
          );
        }

        return ListView.separated(
          physics: const BouncingScrollPhysics(),
          itemCount: docs.length,
          separatorBuilder: (context, index) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final data = docs[index].data();
            final teksti = data['teksti'] as String? ?? '';
            final nga = data['krijuarNgaEmri'] as String? ?? 'Drejtuesi';
            final ts = data['krijuarMe'];
            DateTime? createdAt;
            if (ts is Timestamp) {
              createdAt = ts.toDate();
            }

            final subtitle = createdAt != null
                ? '${createdAt.day.toString().padLeft(2, '0')}.${createdAt.month.toString().padLeft(2, '0')}.${createdAt.year} • $nga'
                : nga;

            return Card(
              child: ListTile(
                title: Text(teksti),
                subtitle: Text(subtitle),
              ),
            );
          },
        );
      },
    );
  }
}

class SendNotificationScreen extends StatefulWidget {
  final String emriAdminit;

  const SendNotificationScreen({super.key, required this.emriAdminit});

  @override
  State<SendNotificationScreen> createState() => _SendNotificationScreenState();
}

class _SendNotificationScreenState extends State<SendNotificationScreen> {
  final _tekstController = TextEditingController();
  bool _teGjithe = true;
  final Set<String> _selectedUserIds = {};

  @override
  void dispose() {
    _tekstController.dispose();
    super.dispose();
  }

  Future<void> _dergoLajmerim() async {
    final tekst = _tekstController.text.trim();
    if (tekst.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ju lutem shkruani tekstin e lajmerimit.'),
        ),
      );
      return;
    }

    if (!_teGjithe && _selectedUserIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Zgjidhni të paktën një përdorues ose shënoni "Të gjithë".',
          ),
        ),
      );
      return;
    }

    final currentUser = FirebaseAuth.instance.currentUser;

    try {
      await FirebaseFirestore.instance.collection('notifications').add({
        'teksti': tekst,
        'krijuarNgaUid': currentUser?.uid,
        'krijuarNgaEmri': widget.emriAdminit,
        'perTeGjithe': _teGjithe,
        'marresit': _teGjithe ? <String>[] : _selectedUserIds.toList(),
        'krijuarMe': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Lajmerimi u dërgua me sukses.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ndodhi një gabim gjatë dërgimit të lajmerimit.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dërgo lajmerim'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _tekstController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Mesazhi i lajmerimit',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Dërgo për:',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            CheckboxListTile(
              value: _teGjithe,
              onChanged: (v) {
                setState(() {
                  _teGjithe = v ?? false;
                  if (_teGjithe) {
                    _selectedUserIds.clear();
                  }
                });
              },
              title: const Text('Të gjithë'),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection('users')
                    .orderBy('emri')
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(child: Text('Gabim: ${snapshot.error}'));
                  }
                  if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                    return const Center(child: Text('Nuk ka përdorues.'));
                  }

                  final docs = snapshot.data!.docs;

                  return ListView(
                    children: docs.map((doc) {
                      final data = doc.data();
                      final emri = data['emri'] as String? ?? 'Pa emër';
                      final email = data['email'] as String? ?? '';
                      final id = doc.id;
                      final aktiv = (data['aktiv'] as bool?) ?? true;

                      return CheckboxListTile(
                        value: _teGjithe
                            ? true
                            : _selectedUserIds.contains(id),
                        onChanged: _teGjithe || !aktiv
                            ? null
                            : (v) {
                                setState(() {
                                  if (v == true) {
                                    _selectedUserIds.add(id);
                                  } else {
                                    _selectedUserIds.remove(id);
                                  }
                                });
                              },
                        title: Text(emri),
                        subtitle: Text(email),
                      );
                    }).toList(),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _dergoLajmerim,
                child: const Text('Dërgo'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _AccountMenuAction {
  changeName,
  changeEmail,
  changePassword,
  logout,
}

class AccountMenuButton extends StatelessWidget {
  const AccountMenuButton({super.key});

  Future<void> _changeName(BuildContext context) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final controller = TextEditingController(text: user.displayName ?? '');

    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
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
                'Ndrysho emrin',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  labelText: 'Emri i ri',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Anulo'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () =>
                        Navigator.of(ctx).pop(controller.text.trim()),
                    child: const Text('Ruaj'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );

    if (result == null || result.isEmpty) return;

    try {
      await user.updateDisplayName(result);
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .update({'emri': result});

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Emri u përditësua me sukses.')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Nuk u arrit të përditësohet emri.'),
          ),
        );
      }
    }
  }

  Future<void> _changeEmail(BuildContext context) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final controller = TextEditingController(text: user.email ?? '');

    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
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
                'Ndrysho email-in',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email i ri',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Anulo'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () =>
                        Navigator.of(ctx).pop(controller.text.trim()),
                    child: const Text('Ruaj'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );

    if (result == null || result.isEmpty) return;

    try {
      await user.verifyBeforeUpdateEmail(result);
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .update({'email': result});

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Email-i u përditësua me sukses.')),
        );
      }
    } on FirebaseAuthException catch (e) {
      String msg = 'Nuk u arrit të përditësohet email-i.';
      if (e.code == 'requires-recent-login') {
        msg = 'Ju lutem hyni sërish dhe provoni përsëri për të ndryshuar email-in.';
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg)),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Nuk u arrit të përditësohet email-i.'),
          ),
        );
      }
    }
  }

  Future<void> _changePassword(BuildContext context) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final controller = TextEditingController();

    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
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
                'Ndrysho fjalëkalimin',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Fjalëkalimi i ri',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Anulo'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () =>
                        Navigator.of(ctx).pop(controller.text.trim()),
                    child: const Text('Ruaj'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );

    if (result == null || result.isEmpty) return;

    try {
      await user.updatePassword(result);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Fjalëkalimi u përditësua me sukses.')),
        );
      }
    } on FirebaseAuthException catch (e) {
      String msg = 'Nuk u arrit të përditësohet fjalëkalimi.';
      if (e.code == 'weak-password') {
        msg = 'Fjalëkalimi është shumë i dobët.';
      } else if (e.code == 'requires-recent-login') {
        msg =
            'Ju lutem hyni sërish dhe provoni përsëri për të ndryshuar fjalëkalimin.';
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg)),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Nuk u arrit të përditësohet fjalëkalimi.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<_AccountMenuAction>(
      icon: const Icon(Icons.more_vert),
      onSelected: (value) async {
        switch (value) {
          case _AccountMenuAction.changeName:
            await _changeName(context);
            break;
          case _AccountMenuAction.changeEmail:
            await _changeEmail(context);
            break;
          case _AccountMenuAction.changePassword:
            await _changePassword(context);
            break;
          case _AccountMenuAction.logout:
            await FirebaseAuth.instance.signOut();
            break;
        }
      },
      itemBuilder: (context) => const [
        PopupMenuItem(
          value: _AccountMenuAction.changeName,
          child: Text('Ndrysho emrin'),
        ),
        PopupMenuItem(
          value: _AccountMenuAction.changeEmail,
          child: Text('Ndrysho email-in'),
        ),
        PopupMenuItem(
          value: _AccountMenuAction.changePassword,
          child: Text('Ndrysho fjalëkalimin'),
        ),
        PopupMenuItem(
          value: _AccountMenuAction.logout,
          child: Text('Dil nga llogaria'),
        ),
      ],
    );
  }
}
/// Screen për shikimin e historikut të ndryshimeve të orarit
class TimetableHistoryScreen extends StatefulWidget {
  const TimetableHistoryScreen({super.key});

  @override
  State<TimetableHistoryScreen> createState() => _TimetableHistoryScreenState();
}

class _TimetableHistoryScreenState extends State<TimetableHistoryScreen> {
  String _filterType = 'all'; // all, class, teacher

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Historiku i ndryshimeve të orarit'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Text('Filtroj: '),
                const SizedBox(width: 12),
                Expanded(
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(
                        value: 'all',
                        label: Text('Të gjitha'),
                      ),
                      ButtonSegment(
                        value: 'class',
                        label: Text('Klasat'),
                      ),
                      ButtonSegment(
                        value: 'teacher',
                        label: Text('Mësuesit'),
                      ),
                    ],
                    selected: {_filterType},
                    onSelectionChanged: (newSelection) {
                      setState(() {
                        _filterType = newSelection.first;
                      });
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('timetable_history')
                  .orderBy('timestamp', descending: true)
                  .limit(500)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text('Gabim: ${snapshot.error}'),
                  );
                }

                if (!snapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(),
                  );
                }

                final allDocs = snapshot.data!.docs;

                // Filter based on type - show only timetable changes, not user account changes
                final docs = allDocs.where((doc) {
                  final type = (doc['type'] as String?) ?? 'unknown';
                  // Only show timetable changes (class and teacher), exclude user_account changes
                  if (type == 'user_account') return false;
                  
                  if (_filterType == 'all') return type == 'class' || type == 'teacher';
                  if (_filterType == 'class') return type == 'class';
                  if (_filterType == 'teacher') return type == 'teacher';
                  return false;
                }).toList();

                if (docs.isEmpty) {
                  return Center(
                    child: Text(
                      _filterType == 'all'
                          ? 'Nuk ka ndryshime të regjistruara ende.'
                          : 'Nuk ka ndryshime të regjistruara për këtë kategori.',
                    ),
                  );
                }

                return ListView.separated(
                  itemCount: docs.length,
                  separatorBuilder: (context, index) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    final data = doc.data() as Map<String, dynamic>;

                    final timestamp = (data['timestamp'] as Timestamp?)?.toDate();
                    final userName = data['userName'] as String? ?? 'I panjohur';
                    final userRole = data['userRole'] as String? ?? 'i panjohur';
                    final type = data['type'] as String? ?? 'unknown';
                    final target = data['target'] as String? ?? 'I panjohur';
                    final action = data['action'] as String? ?? 'ndryshim';

                    return ListTile(
                      leading: CircleAvatar(
                        child: Icon(
                          type == 'class' ? Icons.class_ : Icons.person,
                          color: Colors.white,
                        ),
                      ),
                      title: Text(
                        '$action: $target',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 4),
                          Text(
                            'Nga: $userName (${userRole == 'admin' ? 'Drejtues' : 'Mësues'})',
                            style: const TextStyle(fontSize: 12),
                          ),
                          Text(
                            timestamp != null
                                ? 'Ora: ${timestamp.day}/${timestamp.month}/${timestamp.year} - ${timestamp.hour.toString().padLeft(2, '0')}:${timestamp.minute.toString().padLeft(2, '0')}'
                                : 'Ora: E panjohur',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                      isThreeLine: true,
                      trailing: const Icon(Icons.info_outline),
                      onTap: () {
                        showDialog(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('Detajet e ndryshimit'),
                            content: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _buildDetailRow('Lloji:', type == 'class' ? 'Orari i klasës' : 'Orari i mësuesit'),
                                  _buildDetailRow('Target:', target),
                                  _buildDetailRow('Veprim:', action),
                                  _buildDetailRow('Nga përdoruesi:', userName),
                                  _buildDetailRow(
                                    'Roli:',
                                    userRole == 'admin' ? 'Drejtues' : 'Mësues',
                                  ),
                                  if (timestamp != null)
                                    _buildDetailRow(
                                      'Data dhe Ora:',
                                      '${timestamp.day}/${timestamp.month}/${timestamp.year} - ${timestamp.hour.toString().padLeft(2, '0')}:${timestamp.minute.toString().padLeft(2, '0')}:${timestamp.second.toString().padLeft(2, '0')}',
                                    ),
                                  if (data['details'] != null)
                                    _buildDetailRow('Detaje shtesë:', data['details'].toString()),
                                ],
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text('Mbyll'),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(fontSize: 13),
          ),
        ],
      ),
    );
  }
}

/// Ekrani për menaxhimin e eventeve (vetëm për administratorin)
class ManageEventsScreen extends StatefulWidget {
  const ManageEventsScreen({super.key});

  @override
  State<ManageEventsScreen> createState() => _ManageEventsScreenState();
}

class _ManageEventsScreenState extends State<ManageEventsScreen> with WidgetsBindingObserver {
  DateTime _selectedDate = DateTime.now();
  DateTime _displayedMonth = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _displayedMonth = DateTime.now();
    _selectedDate = DateTime.now();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final now = DateTime.now();
      if (now.year != _displayedMonth.year || now.month != _displayedMonth.month) {
        setState(() {
          _displayedMonth = DateTime(now.year, now.month, 1);
          _selectedDate = DateTime(now.year, now.month, now.day);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shiko / menaxho eventet'),
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('events')
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              final events = snapshot.data?.docs ?? [];
              final eventDates = events
                  .map((doc) {
                    try {
                      final data = doc.data();
                      final timestamp = data['data'] as Timestamp?;
                      return timestamp?.toDate();
                    } catch (e) {
                      return null;
                    }
                  })
                  .whereType<DateTime>()
                  .toList();

              return Column(
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 500),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: _buildCalendar(context, eventDates),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildEventsList(context, events),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildCalendar(BuildContext context, List<DateTime> eventDates) {
    final lastDay = DateTime(_displayedMonth.year, _displayedMonth.month + 1, 0);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left),
                onPressed: () => setState(() => _displayedMonth = DateTime(_displayedMonth.year, _displayedMonth.month - 1)),
              ),
              GestureDetector(
                onTap: () => setState(() => _displayedMonth = DateTime.now()),
                child: Text(
                  '${_getMonthName(_displayedMonth.month)} ${_displayedMonth.year}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right),
                onPressed: () => setState(() => _displayedMonth = DateTime(_displayedMonth.year, _displayedMonth.month + 1)),
              ),
            ],
          ),
        ),
        SizedBox(
          width: double.infinity,
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: const [Text('M'), Text('T'), Text('M'), Text('E'), Text('P'), Text('S'), Text('D')],
              ),
              const SizedBox(height: 8),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                ),
                itemCount: lastDay.day,
                itemBuilder: (context, index) {
                  final date = DateTime(_displayedMonth.year, _displayedMonth.month, index + 1);
                  final hasEvent = eventDates.any((d) => d.year == date.year && d.month == date.month && d.day == date.day);
                  final isSelected = _selectedDate.year == date.year && _selectedDate.month == date.month && _selectedDate.day == date.day;

                  return GestureDetector(
                    onTap: () => setState(() => _selectedDate = date),
                    child: Container(
                      decoration: BoxDecoration(
                        color: isSelected ? Colors.indigo : hasEvent ? Colors.indigo.shade100 : null,
                        border: Border.all(color: isSelected ? Colors.indigo : Colors.grey.shade300),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Text(
                          '${index + 1}',
                          style: TextStyle(
                            color: isSelected ? Colors.white : null,
                            fontWeight: hasEvent ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => _showEventDialog(context, null),
          icon: const Icon(Icons.add),
          label: const Text('Shto event'),
        ),
      ],
    );
  }

  Widget _buildEventsList(BuildContext context, List<QueryDocumentSnapshot<Map<String, dynamic>>> allEvents) {
    final dayEvents = allEvents.where((doc) {
      try {
        final data = doc.data();
        final timestamp = data['data'] as Timestamp?;
        if (timestamp == null) return false;
        final date = timestamp.toDate();
        return date.year == _selectedDate.year && date.month == _selectedDate.month && date.day == _selectedDate.day;
      } catch (e) {
        return false;
      }
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Eventet e ${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        dayEvents.isEmpty
            ? Text('Nuk ka evente për këtë datë.', style: TextStyle(color: Colors.grey.shade600))
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: dayEvents.length,
                separatorBuilder: (context, index) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final doc = dayEvents[index];
                  final data = doc.data();
                  final titull = data['titull'] as String? ?? 'Pa titull';
                  final ora = data['ora'] as String? ?? '';
                  final pershkrim = data['pershkrim'] as String? ?? '';

                  return ListTile(
                    title: Text(titull),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (ora.isNotEmpty) Text('Ora: $ora', style: const TextStyle(fontSize: 12)),
                        if (pershkrim.isNotEmpty) Text(pershkrim, style: const TextStyle(fontSize: 12), maxLines: 2, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(icon: const Icon(Icons.edit), onPressed: () => _showEventDialog(context, doc)),
                        IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => _deleteEvent(doc.id)),
                      ],
                    ),
                  );
                },
              ),
      ],
    );
  }

  void _showEventDialog(BuildContext context, QueryDocumentSnapshot<Map<String, dynamic>>? event) {
    final titullController = TextEditingController(text: event?.data()['titull'] as String? ?? '');
    final oraController = TextEditingController(text: event?.data()['ora'] as String? ?? '');
    final pershkrimController = TextEditingController(text: event?.data()['pershkrim'] as String? ?? '');

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(event == null ? 'Shto event të ri' : 'Ndryshim eventi'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: titullController, decoration: const InputDecoration(labelText: 'Titull', hintText: 'Tituli i eventit')),
              const SizedBox(height: 12),
              TextField(controller: oraController, decoration: const InputDecoration(labelText: 'Ora', hintText: 'p.sh. 14:30')),
              const SizedBox(height: 12),
              TextField(controller: pershkrimController, decoration: const InputDecoration(labelText: 'Përshkrim', hintText: 'Përshkrimi i eventit'), maxLines: 3),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Anulo')),
          FilledButton(
            onPressed: () async {
              await _saveEvent(event?.id, titullController.text, oraController.text, pershkrimController.text);
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Ruaj'),
          ),
        ],
      ),
    );
  }

  Future<void> _saveEvent(String? eventId, String titull, String ora, String pershkrim) async {
    if (titull.isEmpty) return;
    try {
      final eventData = {'titull': titull, 'ora': ora, 'pershkrim': pershkrim, 'data': Timestamp.fromDate(_selectedDate), 'ndryshuar': FieldValue.serverTimestamp()};
      if (eventId == null) {
        await FirebaseFirestore.instance.collection('events').add({...eventData, 'krijuar': FieldValue.serverTimestamp()});
        await logUserChange(targetUserEmail: 'event_system', action: 'Shtim eventi', details: 'Event i ri: $titull në ${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}');
      } else {
        await FirebaseFirestore.instance.collection('events').doc(eventId).update(eventData);
        await logUserChange(targetUserEmail: 'event_system', action: 'Ndryshim eventi', details: 'Ndryshim eventi: $titull në ${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}');
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(eventId == null ? 'Eventi u shtua me sukses.' : 'Eventi u ndryshua me sukses.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nuk u arrit të ruhet eventi.')));
    }
  }

  Future<void> _deleteEvent(String eventId) async {
    try {
      await FirebaseFirestore.instance.collection('events').doc(eventId).delete();
      await logUserChange(targetUserEmail: 'event_system', action: 'Fshirje eventi', details: 'Fshirje eventi');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Eventi u fshi me sukses.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nuk u arrit të fshihet eventi.')));
    }
  }

  String _getMonthName(int month) {
    const months = ['Janar', 'Shkurt', 'Mars', 'Prill', 'Maj', 'Qershor', 'Korrik', 'Gusht', 'Shtator', 'Tetor', 'Nëntor', 'Dhjetor'];
    return months[month - 1];
  }
}

/// Ekrani për shikimin e eventeve (vetëm lexim për mësuesit)
class ViewEventsScreen extends StatefulWidget {
  const ViewEventsScreen({super.key});

  @override
  State<ViewEventsScreen> createState() => _ViewEventsScreenState();
}

class _ViewEventsScreenState extends State<ViewEventsScreen> with WidgetsBindingObserver {
  DateTime _selectedDate = DateTime.now();
  DateTime _displayedMonth = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _displayedMonth = DateTime.now();
    _selectedDate = DateTime.now();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final now = DateTime.now();
      if (now.year != _displayedMonth.year || now.month != _displayedMonth.month) {
        setState(() {
          _displayedMonth = DateTime(now.year, now.month, 1);
          _selectedDate = DateTime(now.year, now.month, now.day);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Shiko eventet')),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance.collection('events').snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
              final events = snapshot.data?.docs ?? [];
              final eventDates = events.map((doc) {
                try {
                  final data = doc.data();
                  final timestamp = data['data'] as Timestamp?;
                  return timestamp?.toDate();
                } catch (e) {
                  return null;
                }
              }).whereType<DateTime>().toList();

              return Column(
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 500),
                      child: Card(child: Padding(padding: const EdgeInsets.all(16), child: _buildCalendar(context, eventDates))),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildEventsList(context, events),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildCalendar(BuildContext context, List<DateTime> eventDates) {
    final lastDay = DateTime(_displayedMonth.year, _displayedMonth.month + 1, 0);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left),
                onPressed: () => setState(() => _displayedMonth = DateTime(_displayedMonth.year, _displayedMonth.month - 1)),
              ),
              GestureDetector(
                onTap: () => setState(() => _displayedMonth = DateTime.now()),
                child: Text('${_getMonthName(_displayedMonth.month)} ${_displayedMonth.year}', style: Theme.of(context).textTheme.titleMedium),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right),
                onPressed: () => setState(() => _displayedMonth = DateTime(_displayedMonth.year, _displayedMonth.month + 1)),
              ),
            ],
          ),
        ),
        SizedBox(
          width: double.infinity,
          child: Column(
            children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: const [Text('M'), Text('T'), Text('M'), Text('E'), Text('P'), Text('S'), Text('D')]),
              const SizedBox(height: 8),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, mainAxisSpacing: 8, crossAxisSpacing: 8),
                itemCount: lastDay.day,
                itemBuilder: (context, index) {
                  final date = DateTime(_displayedMonth.year, _displayedMonth.month, index + 1);
                  final hasEvent = eventDates.any((d) => d.year == date.year && d.month == date.month && d.day == date.day);
                  final isSelected = _selectedDate.year == date.year && _selectedDate.month == date.month && _selectedDate.day == date.day;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedDate = date),
                    child: Container(
                      decoration: BoxDecoration(
                        color: isSelected ? Colors.indigo : hasEvent ? Colors.indigo.shade100 : null,
                        border: Border.all(color: isSelected ? Colors.indigo : Colors.grey.shade300),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(child: Text('${index + 1}', style: TextStyle(color: isSelected ? Colors.white : null, fontWeight: hasEvent ? FontWeight.bold : FontWeight.normal))),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEventsList(BuildContext context, List<QueryDocumentSnapshot<Map<String, dynamic>>> allEvents) {
    final dayEvents = allEvents.where((doc) {
      try {
        final data = doc.data();
        final timestamp = data['data'] as Timestamp?;
        if (timestamp == null) return false;
        final date = timestamp.toDate();
        return date.year == _selectedDate.year && date.month == _selectedDate.month && date.day == _selectedDate.day;
      } catch (e) {
        return false;
      }
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Eventet e ${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        dayEvents.isEmpty
            ? Text('Nuk ka evente për këtë datë.', style: TextStyle(color: Colors.grey.shade600))
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: dayEvents.length,
                separatorBuilder: (context, index) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final doc = dayEvents[index];
                  final data = doc.data();
                  final titull = data['titull'] as String? ?? 'Pa titull';
                  final ora = data['ora'] as String? ?? '';
                  final pershkrim = data['pershkrim'] as String? ?? '';

                  return ListTile(
                    title: Text(titull),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (ora.isNotEmpty) Text('Ora: $ora', style: const TextStyle(fontSize: 12)),
                        if (pershkrim.isNotEmpty) Text(pershkrim, style: const TextStyle(fontSize: 12), maxLines: 2, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                    trailing: const Icon(Icons.info_outline),
                    onTap: () {
                      showDialog(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: Text(titull),
                          content: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (ora.isNotEmpty) Text('Ora: $ora'),
                              const SizedBox(height: 8),
                              if (pershkrim.isNotEmpty) Text(pershkrim),
                            ],
                          ),
                          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Mbyll'))],
                        ),
                      );
                    },
                  );
                },
              ),
      ],
    );
  }

  String _getMonthName(int month) {
    const months = ['Janar', 'Shkurt', 'Mars', 'Prill', 'Maj', 'Qershor', 'Korrik', 'Gusht', 'Shtator', 'Tetor', 'Nëntor', 'Dhjetor'];
    return months[month - 1];
  }
}