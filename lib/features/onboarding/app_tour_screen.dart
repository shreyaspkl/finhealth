import 'package:material_ui/material_ui.dart';

/// First-run tour. Also reachable from Settings to replay it.
class AppTourScreen extends StatefulWidget {
  const AppTourScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<AppTourScreen> createState() => _AppTourScreenState();
}

class _TourPage {
  const _TourPage({
    required this.icon,
    required this.title,
    required this.body,
    this.asset,
  });

  final IconData icon;
  final String title;
  final String body;
  final String? asset;
}

const _pages = <_TourPage>[
  _TourPage(
    icon: Icons.account_balance_wallet_rounded,
    asset: 'assets/branding/fintrack-logo.png',
    title: 'Welcome to FinTrack',
    body:
        'Your private money picture: what you own, what you owe, and what you '
        'plan to spend — all on this device, no account, works offline.',
  ),
  _TourPage(
    icon: Icons.space_dashboard_rounded,
    title: 'Home is your overview',
    body:
        'Net worth, money owed, this month\'s budget and your holdings at a glance. '
        'Tap any tile to jump straight to that tab.',
  ),
  _TourPage(
    icon: Icons.calendar_month_rounded,
    title: 'Budget the month',
    body:
        'Set your monthly income, then add rows for what you already spent and '
        'what is still planned. Left = income minus spent and planned.',
  ),
  _TourPage(
    icon: Icons.handshake_rounded,
    title: 'Track who owes whom',
    body:
        'Record money you lent or borrowed per person, with a description, '
        'partial payments and due dates. Settle it when it is done.',
  ),
  _TourPage(
    icon: Icons.show_chart_rounded,
    title: 'Holdings holds the detail',
    body:
        'The net-worth dashboard, trend and allocation live here. Tap Assets or '
        'Liabilities to search, sort and edit individual holdings.',
  ),
];

class _AppTourScreenState extends State<AppTourScreen> {
  final _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_index == _pages.length - 1) {
      widget.onDone();
      return;
    }
    _controller.nextPage(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final last = _index == _pages.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: widget.onDone,
                child: const Text('Skip'),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _pages.length,
                onPageChanged: (value) => setState(() => _index = value),
                itemBuilder: (context, index) {
                  final page = _pages[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          height: 84,
                          width: 84,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(26),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: page.asset == null
                              ? Icon(
                                  page.icon,
                                  size: 40,
                                  color: theme.colorScheme.onPrimaryContainer,
                                )
                              : Image.asset(
                                  page.asset!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Icon(
                                    page.icon,
                                    size: 40,
                                    color: theme.colorScheme.onPrimaryContainer,
                                  ),
                                ),
                        ),
                        const SizedBox(height: 26),
                        Text(
                          page.title,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          page.body,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < _pages.length; i++)
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          height: 6,
                          width: i == _index ? 20 : 6,
                          decoration: BoxDecoration(
                            color: i == _index
                                ? theme.colorScheme.primary
                                : theme.colorScheme.outlineVariant,
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: _next,
                    child: Text(last ? 'Start using FinTrack' : 'Next'),
                  ),
                  const SizedBox(height: 4),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
