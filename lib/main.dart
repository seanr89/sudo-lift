import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const SudoLiftApp());
}

class SudoLiftApp extends StatelessWidget {
  const SudoLiftApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sudo Lift',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: const Scaffold(
        body: Center(
          child: Text('Sudo Lift'),
        ),
      ),
    );
  }
}
