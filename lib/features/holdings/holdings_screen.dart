import 'package:material_ui/material_ui.dart';

class HoldingsScreen extends StatelessWidget {
  const HoldingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Holdings')),
      body: const SafeArea(top: false, child: Center(child: Text('Holdings'))),
    );
  }
}
