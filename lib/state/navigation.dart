import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Top-level destinations. The order here is the tab order in the app shell.
enum AppTab { home, budget, owed, holdings, settings }

final selectedTabProvider = NotifierProvider<SelectedTabNotifier, AppTab>(
  SelectedTabNotifier.new,
);

class SelectedTabNotifier extends Notifier<AppTab> {
  @override
  AppTab build() => AppTab.home;

  void select(AppTab tab) => state = tab;
}
