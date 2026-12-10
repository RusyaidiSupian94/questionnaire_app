import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'pages/home_page.dart';
import 'pages/login_page.dart';
import 'pages/respond_page.dart';
import 'pages/set_password_page.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ThemeController.instance.load();
  await Session.instance.load();
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});

  // Hash-based URLs: /#/respond/<token>, /#/set-password/<token>. Everything else is the home page.
  Route<dynamic> _route(RouteSettings settings) {
    final seg = Uri.parse(settings.name ?? '/').pathSegments;
    final Widget page;
    if (seg.length == 2 && seg[0] == 'set-password') {
      page = SetPasswordPage(token: seg[1]);
    } else if (seg.length == 2 && seg[0] == 'respond') {
      page = AuthGate(child: RespondPage(token: seg[1]));
    } else {
      page = const AuthGate(child: HomePage());
    }
    return MaterialPageRoute(settings: settings, builder: (_) => page);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ThemeController.instance,
      builder: (context, _) => MaterialApp(
        title: 'Soal Selidik',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeController.instance.mode,
        onGenerateRoute: _route,
      ),
    );
  }
}

/// Shows the login page until the user is signed in, then shows [child] on the same URL.
class AuthGate extends StatelessWidget {
  final Widget child;
  const AuthGate({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Session.instance,
      builder: (context, _) => Session.instance.loggedIn ? child : const LoginPage(),
    );
  }
}
