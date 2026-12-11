import 'package:flutter/material.dart';

/// Loads once, shows a spinner meanwhile, and on failure offers Retry (a
/// fresh request) and Go back.
class LoadThenShow<T> extends StatefulWidget {
  const LoadThenShow({
    super.key,
    required this.load,
    required this.failure,
    required this.builder,
  });

  final Future<T> Function() load;
  final String failure;
  final Widget Function(BuildContext context, T data) builder;

  @override
  State<LoadThenShow<T>> createState() => _LoadThenShowState<T>();
}

class _LoadThenShowState<T> extends State<LoadThenShow<T>> {
  late Future<T> _future = widget.load();

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: _future,
    builder: (BuildContext context, AsyncSnapshot<T> snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (snapshot.hasError || !snapshot.hasData) {
        return Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(widget.failure),
                TextButton(
                  onPressed: () => setState(() {
                    _future = widget.load();
                  }),
                  child: const Text('Retry'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Go back'),
                ),
              ],
            ),
          ),
        );
      }
      return widget.builder(context, snapshot.data as T);
    },
  );
}
