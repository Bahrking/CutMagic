import 'package:flutter/material.dart';

void main() => runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark(),
    home: const Home()));

class Home extends StatelessWidget {
  const Home({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF06021C),
      appBar: AppBar(title: const Text('BG Remover Pro')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.content_cut, size: 100, color: Colors.purple),
            const SizedBox(height: 30),
            FilledButton(
              onPressed: () {},
              child: const Text('اختيار صورة'),
            ),
          ],
        ),
      ),
    );
  }
}
