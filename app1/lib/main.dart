import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'screens/auth/login_screen.dart';
import 'screens/admin/admin_dashboard_screen.dart';
import 'screens/company/company_dashboard_screen.dart';
import 'screens/company/company_finder_screen.dart';
import 'screens/supplier/supplier_dashboard_screen.dart';
import 'screens/supplier/supplier_manager_dashboard_screen.dart';
import 'screens/executive/executive_dashboard_screen.dart';
import 'package:google_fonts/google_fonts.dart';
import 'services/fcm_service.dart';
import 'services/base_service.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  final prefs = await SharedPreferences.getInstance();
  BaseService.restoreAccessToken(prefs.getString('apiAccessToken'));
  
  await FcmService.initialize(navKey: navigatorKey);
  
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  
  final String lastAccountType = prefs.getString('lastAccountType') ?? '';

  final bool isCompanyLoggedIn = prefs.getBool('isLoggedIn') ?? false;
  final bool isEndUserLoggedIn = prefs.getBool('isEndUserLoggedIn') ?? false;
  final bool isSupplierLoggedIn = prefs.getBool('isSupplierLoggedIn') ?? false;
  final bool isExecutiveLoggedIn = prefs.getBool('isExecutiveLoggedIn') ?? false;

  final bool isManagerLoggedIn = prefs.getBool('isManagerLoggedIn') ?? false;

  Widget initialScreen = const LoginScreen();

  switch (lastAccountType) {
    case 'manager':
      if (isManagerLoggedIn) {
        final String userName = prefs.getString('supplierManagerName') ?? 'Manager';
        initialScreen = SupplierManagerDashboardScreen(userName: userName);
      }
      break;

    case 'executive':
      if (isExecutiveLoggedIn) {
        final String userName = prefs.getString('executiveName') ?? 'Executive';
        final int executiveId = prefs.getInt('executiveId') ?? 0;
        final int managerId = prefs.getInt('managerId') ?? 0;
        initialScreen = ExecutiveDashboardScreen(
          executiveName: userName,
          executiveId: executiveId,
          managerId: managerId,
        );
      }
      break;

    case 'supplier':
      if (isSupplierLoggedIn) {
        final String userName = prefs.getString('supplierName') ?? 'User';
        initialScreen = SupplierDashboardScreen(userName: userName);
      }
      break;

    case 'enduser':
      if (isEndUserLoggedIn) {
        final String userName = prefs.getString('endUserName') ?? 'User';
        final String userEmail = prefs.getString('endUserEmail') ?? '';
        initialScreen = CompanyFinderScreen(
          userName: userName,
          userEmail: userEmail,
        );
      }
      break;

    case 'company':
      if (isCompanyLoggedIn) {
        final String userName = prefs.getString('loggedInUserName') ?? 'User';
        final String userEmail = prefs.getString('loggedInUserEmail') ?? '';
        final int userId = prefs.getInt('loggedInUserId') ?? 0;
        final String companyName = prefs.getString('companyName') ?? '';
        
        if (userName.toLowerCase() == 'admin') {
          initialScreen = const AdminDashboardScreen();
        } else {
          initialScreen = CompanyDashboardScreen(
            userName: userName,
            userEmail: userEmail,
            userId: userId,
            companyName: companyName,
          );
        }
      }
      break;

    default:
      // Fallback only if lastAccountType is empty/unknown
      if (isManagerLoggedIn) {
        final String userName = prefs.getString('supplierManagerName') ?? 'Manager';
        initialScreen = SupplierManagerDashboardScreen(userName: userName);
      } else if (isExecutiveLoggedIn) {
        final String userName = prefs.getString('executiveName') ?? 'Executive';
        final int executiveId = prefs.getInt('executiveId') ?? 0;
        final int managerId = prefs.getInt('managerId') ?? 0;
        initialScreen = ExecutiveDashboardScreen(
          executiveName: userName,
          executiveId: executiveId,
          managerId: managerId,
        );
      } else if (isSupplierLoggedIn) {
        final String userName = prefs.getString('supplierName') ?? 'User';
        initialScreen = SupplierDashboardScreen(userName: userName);
      } else if (isEndUserLoggedIn) {
        final String userName = prefs.getString('endUserName') ?? 'User';
        final String userEmail = prefs.getString('endUserEmail') ?? '';
        initialScreen = CompanyFinderScreen(
          userName: userName,
          userEmail: userEmail,
        );
      } else if (isCompanyLoggedIn) {
        final String userName = prefs.getString('loggedInUserName') ?? 'User';
        final String userEmail = prefs.getString('loggedInUserEmail') ?? '';
        final int userId = prefs.getInt('loggedInUserId') ?? 0;
        final String companyName = prefs.getString('companyName') ?? '';
        
        if (userName.toLowerCase() == 'admin') {
          initialScreen = const AdminDashboardScreen();
        } else {
          initialScreen = CompanyDashboardScreen(
            userName: userName,
            userEmail: userEmail,
            userId: userId,
            companyName: companyName,
          );
        }
      }
      break;
  }

  runApp(MyApp(initialScreen: initialScreen));
}

class MyApp extends StatefulWidget {
  final Widget initialScreen;

  const MyApp({
    super.key,
    required this.initialScreen,
  });

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      FcmService.checkPendingNotification();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'Frontlly Finder',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.light,
        textTheme: GoogleFonts.outfitTextTheme(),
        useMaterial3: true,
        primaryColor: const Color(0xFF29B6F6),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF29B6F6),
          brightness: Brightness.light,
        ),
      ),
      home: widget.initialScreen,
    );
  }
}
