import 'package:flutter/material.dart';

import '../content_repository.dart';
import '../models.dart';
import '../smooth_scroll.dart';
import 'practice_screen.dart';

void navigateToPractice(BuildContext context, String text, bool single) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (BuildContext context) =>
        PracticeScreen(text: text, single: single),
  ));
}

/// 首页：今日一帖 + 自由练习
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<PoemItem> _daily;
  final TextEditingController _input = TextEditingController();
  final SmoothScrollController _scroll = SmoothScrollController();

  @override
  void initState() {
    super.initState();
    _daily = contentRepo.dailyPoem();
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Text('今日一帖',
            style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 12),
        FutureBuilder<PoemItem>(
          future: _daily,
          builder: (BuildContext context, AsyncSnapshot<PoemItem> snapshot) {
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final PoemItem poem = snapshot.data!;
            return Card(
              child: InkWell(
                onTap: () => navigateToPractice(context, poem.text, false),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          Expanded(
                            child: Text(poem.title,
                                style:
                                    Theme.of(context).textTheme.titleMedium,
                                overflow: TextOverflow.ellipsis),
                          ),
                          Text(poem.author,
                              style:
                                  Theme.of(context).textTheme.bodySmall,
                              textScaleFactor: 1),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        poem.text,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Row(
                        children: <Widget>[
                          TextButton(
                            onPressed: () => navigateToPractice(
                                context, poem.text, false),
                            child: const Text('整篇练习'),
                          ),
                          TextButton(
                            onPressed: () => navigateToPractice(
                                context, poem.text, true),
                            child: const Text('单字练习'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        Text('自由练习',
            style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 12),
        TextField(
          controller: _input,
          minLines: 3,
          maxLines: 5,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            labelText: '输入要练习的字或句子',
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            Expanded(
              child: ElevatedButton(
                onPressed: _input.text.trim().isNotEmpty
                    ? () =>
                        navigateToPractice(context, _input.text, false)
                    : null,
                child: const Text('开始练习'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton(
                onPressed: _input.text.trim().isNotEmpty
                    ? () => navigateToPractice(context, _input.text, true)
                    : null,
                child: const Text('单字练习'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
