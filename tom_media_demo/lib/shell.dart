import 'package:flutter/material.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';

/// One entry of the demo: a module or a page.
final class DemoSection {
  const DemoSection({
    required this.title,
    required this.icon,
    required this.description,
    required this.build,
  });

  /// The name in the navigation (`Record`, `Camera`, …).
  final String title;
  final IconData icon;

  /// One sentence saying what the entry does.
  final String description;

  /// The entry's page, given the session.
  final Widget Function(BuildContext context, DemoSession session) build;
}

/// What the pages of one run of the demo share: the device and the reports
/// made so far.
final class DemoSession extends ChangeNotifier {
  DemoSession(this.device);

  final DemoDevice device;
  final List<DemoReport> _reports = [];

  /// Every report of this run, newest last.
  List<DemoReport> get reports => List.unmodifiable(_reports);

  void addReport(DemoReport report) {
    _reports.add(report);
    notifyListeners();
  }
}

/// The demo's frame: a navigation rail on a wide window, a bar below on a
/// phone, and the chosen section's page.
class DemoShell extends StatefulWidget {
  const DemoShell({super.key, required this.sections, required this.session});

  final List<DemoSection> sections;
  final DemoSession session;

  @override
  State<DemoShell> createState() => _DemoShellState();
}

class _DemoShellState extends State<DemoShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final DemoSection section = widget.sections[_index];
    final Widget page = KeyedSubtree(
      key: ValueKey<String>(section.title),
      child: section.build(context, widget.session),
    );
    final bool wide = MediaQuery.sizeOf(context).width >= 720;
    final AppBar bar = AppBar(
      title: Text(section.title),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(20),
        child: Padding(
          padding: const EdgeInsets.only(left: 16, bottom: 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              section.description,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
      ),
    );
    if (wide) {
      return Scaffold(
        appBar: bar,
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _index,
              labelType: NavigationRailLabelType.all,
              onDestinationSelected: (int i) => setState(() => _index = i),
              destinations: [
                for (final DemoSection s in widget.sections)
                  NavigationRailDestination(
                    icon: Icon(s.icon),
                    label: Text(s.title),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: page),
          ],
        ),
      );
    }
    // Eight entries are too many for a bar below: a phone lists them in a
    // drawer.
    return Scaffold(
      appBar: bar,
      body: page,
      drawer: NavigationDrawer(
        selectedIndex: _index,
        onDestinationSelected: (int i) {
          setState(() => _index = i);
          Navigator.of(context).pop();
        },
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(28, 16, 16, 10),
            child: Text('Tom Media Demo'),
          ),
          for (final DemoSection s in widget.sections)
            NavigationDrawerDestination(
              icon: Icon(s.icon),
              label: Text(s.title),
            ),
        ],
      ),
    );
  }
}
