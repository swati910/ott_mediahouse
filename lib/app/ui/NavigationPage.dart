import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_house/app/core/constant/image_constant.dart';
import 'package:media_house/app/provider/themeProvider.dart';
import 'package:media_house/app/ui/pages/analytics_page/analyticsPage.dart';
import 'package:media_house/app/ui/pages/dashboard_page/dashboardpage.dart';
import 'package:media_house/app/ui/pages/document_page/documentpage.dart';
import 'package:media_house/app/ui/pages/notification_page/notifications_screen.dart';
import 'package:media_house/app/ui/pages/released_content_page/released_content.dart';
import 'package:media_house/app/ui/pages/revenue_management_page/revenue_management_page.dart';
import 'package:media_house/app/ui/pages/allContent_page/allContent.dart';
import 'package:media_house/app/ui/pages/profile%20page/ProfilePage.dart';
import 'package:media_house/app/ui/pages/settings_page/settings_page.dart';
import 'package:media_house/app/ui/pages/settlemet_page/SettlementPage.dart';
import 'package:media_house/app/ui/pages/uploadContent_page/select_upload_type.dart';
import 'package:media_house/app/ui/pages/wallet_page/wallet_page.dart';
import 'package:media_house/device/utils/ResponsiveWidget.dart';
import 'package:provider/provider.dart';

class NavigationPage extends StatefulWidget {
  const NavigationPage({super.key});

  @override
  // ignore: library_private_types_in_public_api
  _NavigationPageState createState() => _NavigationPageState();
}

class _NavigationPageState extends State<NavigationPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _selectedIndex = 0;

  final List<PageData> _pages = [
    PageData(title: 'Dashboard', page: DashboardPage()),
    PageData(title: 'Released Content', page: ReleasedContentPage()),
    PageData(title: 'All Content', page: AllContentPage()),
    /*   PageData(title: 'Shorts', page: ShortsPage()),
    PageData(title: 'Series', page: SeriesPage()), */
    PageData(title: 'Analytics', page: AnalyticsPage()),
    PageData(title: 'Revenue Management', page: RevenueManagementPage()),
    PageData(title: 'Documents', page: DocumentsPage()),
    PageData(title: 'Settlement', page: SettlementPage()),
    PageData(title: 'Wallet', page: WalletPage()),
    PageData(title: 'Notifications', page: NotificationsScreen()),
    PageData(title: 'Profile', page: ProfilePage()),
    PageData(title: 'Settings', page: ProductionSettingsPage()),
  ];

  final List<IconData> _icons = [
    Icons.dashboard_outlined,
    Icons.play_circle_outline_sharp,
    Icons.hourglass_top_outlined,
    /*  Icons.play_circle_fill_sharp,
    Icons.play_circle_fill_sharp, */
    Icons.bar_chart_sharp,
    Icons.table_chart_outlined,
    Icons.document_scanner_outlined,
    Icons.transform_sharp,
    Icons.account_balance_wallet_outlined,
    Icons.notifications_active_outlined,
    Icons.person,
    Icons.settings
  ];

  @override
  Widget build(BuildContext context) {
    var selectedThemeData =
        Provider.of<ThemeProvider>(context, listen: false).getTheme;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBackNavigation();
      },
      child: Scaffold(
        key: _scaffoldKey,
        appBar: ResponsiveWidget.isDesktop(context)
            ? null
            : AppBar(
                centerTitle: true,
                title: Text(
                  _pages[_selectedIndex].title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                backgroundColor: selectedThemeData.primaryColor,
                leading: IconButton(
                  icon: const Icon(
                    Icons.menu,
                    color: Colors.white,
                  ),
                  onPressed: () {
                    _scaffoldKey.currentState!.openDrawer();
                  },
                ),
                actions: [
                  IconButton(
                    highlightColor: selectedThemeData.primaryColor,
                    tooltip: "Upload Content",
                    onPressed: () {
                      showDialog(
                        context: context,
                        barrierDismissible: false,
                        builder: (_) => SelectUploadTypeDialog(),
                      );
                    },
                    icon: Icon(
                      Icons.file_upload_outlined,
                      color: Colors.white,
                    ),
                  ),
                  IconButton(
                    onPressed: () {
                      _selectPageByTitle('Profile');
                    },
                    icon: Icon(
                      Icons.account_circle_sharp,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
        drawer: ResponsiveWidget.isDesktop(context)
            ? null
            : Drawer(child: _buildDrawerContent(context)),
        body: Row(
          children: [
            if (ResponsiveWidget.isDesktop(context))
              // Material (not a coloured Container) so the menu items'
              // hover/selection ink is visible.
              Material(
                color: selectedThemeData.cardColor,
                child: SizedBox(
                  width: 250,
                  child: _buildDrawerContent(context),
                ),
              ),
            Expanded(child: _pages[_selectedIndex].page),
          ],
        ),
      ),
    );
  }

  Future<void> _handleBackNavigation() async {
    if (!mounted) return;
    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
      Navigator.of(context).pop();
      return;
    }

    if (_selectedIndex != 0) {
      setState(() {
        _selectedIndex = 0;
      });
      return;
    }

    // Root of the signed-in app: confirm before leaving. Only one dialog
    // at a time; the session is kept either way (no logout).
    if (_exitDialogOpen) return;
    _exitDialogOpen = true;
    final shouldExit = await _showExitAppDialog();
    _exitDialogOpen = false;
    if (shouldExit == true) {
      // Android closes the app; on web the browser leaves the portal
      // (tabs cannot be closed by a page); iOS does not allow apps to
      // close themselves, so this is a no-op there.
      SystemNavigator.pop();
    }
  }

  bool _exitDialogOpen = false;

  void _selectPageByTitle(String title) {
    final index = _pages.indexWhere((page) => page.title == title);
    if (index < 0) return;
    setState(() {
      _selectedIndex = index;
    });
  }

  Future<bool?> _showExitAppDialog() {
    final selectedThemeData =
        Provider.of<ThemeProvider>(context, listen: false).getTheme;

    return showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: selectedThemeData.cardColor,
          title: Text(
            'Exit Application',
            style: TextStyle(color: selectedThemeData.canvasColor),
          ),
          content: Text(
            'Are you sure you want to exit the application?',
            style: TextStyle(color: selectedThemeData.canvasColor),
          ),
          actions: [
            TextButton(
              key: const Key('exitCancel'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(
                'Cancel',
                style: TextStyle(color: selectedThemeData.primaryColor),
              ),
            ),
            ElevatedButton(
              key: const Key('exitConfirm'),
              style: ElevatedButton.styleFrom(
                backgroundColor: selectedThemeData.primaryColor,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text(
                'Exit',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildNavGroup(String group, ThemeData theme) {
    final indices = [
      for (var i = 0; i < _pages.length; i++)
        if (_pages[i].group == group) i,
    ];
    final groupSelected = indices.contains(_selectedIndex);
    final groupColor =
        groupSelected ? theme.primaryColor : theme.canvasColor;
    return Theme(
      data: theme.copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        key: PageStorageKey<String>('navGroup:$group'),
        initiallyExpanded: groupSelected,
        leading: Icon(Icons.currency_rupee, color: groupColor),
        title: Text(group, style: TextStyle(color: groupColor)),
        iconColor: theme.primaryColor,
        collapsedIconColor: theme.canvasColor,
        textColor: theme.primaryColor,
        collapsedTextColor: theme.canvasColor,
        childrenPadding: const EdgeInsets.only(left: 16),
        children: [
          for (final index in indices)
            ListTile(
              leading: Icon(
                _icons[index],
                color: _selectedIndex == index
                    ? theme.primaryColor
                    : theme.canvasColor,
              ),
              title: Text(
                _pages[index].title,
                style: TextStyle(
                  color: _selectedIndex == index
                      ? theme.primaryColor
                      : theme.canvasColor,
                ),
              ),
              selected: _selectedIndex == index,
              onTap: () {
                setState(() {
                  _selectedIndex = index;
                });
                if (!ResponsiveWidget.isDesktop(context)) {
                  Navigator.pop(context); // Close drawer on mobile/tablet
                }
              },
            ),
        ],
      ),
    );
  }

  Widget _buildDrawerContent(BuildContext context) {
    var themeProvider = Provider.of<ThemeProvider>(context, listen: true);
    var selectedThemeData = themeProvider.getTheme;
    bool isDark = selectedThemeData.brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DrawerHeader(
          decoration: BoxDecoration(
            color: selectedThemeData.primaryColor,
          ),
          child: Hero(
            tag: "logo",
            child: ClipRRect(
              borderRadius: BorderRadiusGeometry.circular(25),
              child: Image.asset(
                ImageConstant.logo,
              ),
            ),
          ),
        ),
        Row(
          children: [
            // ResponsiveWidget.isDesktop(context)
            //     ? IconButton(
            //         tooltip: "Notifications",
            //         onPressed: () {},
            //         icon: Icon(
            //           Icons.notifications_on_sharp,
            //           color: selectedThemeData.canvasColor,
            //         ),
            //       )
            //     : Text(''),
            Expanded(
              child: Divider(
                color: selectedThemeData.primaryColor,
                thickness: 1,
              ),
            ),
            IconButton(
              tooltip: "Theme",
              icon: Icon(
                isDark ? Icons.wb_sunny_outlined : Icons.nightlight_round,
                color: selectedThemeData.canvasColor,
              ),
              onPressed: () {
                themeProvider.toggleTheme(); // Toggle the theme
              },
            ),
          ],
        ),
        SizedBox(
          height: ResponsiveWidget.isDesktop(context) ? 0 : 1,
        ),
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.zero,
            itemCount: _pages.length,
            itemBuilder: (context, index) {
              final group = _pages[index].group;
              if (group != null) {
                // Grouped pages render once, as an expandable section at
                // the position of the group's first page.
                final first = _pages.indexWhere((p) => p.group == group);
                if (first != index) return const SizedBox.shrink();
                return _buildNavGroup(group, selectedThemeData);
              }
              return ListTile(
                leading: Icon(
                  _icons[index],
                  color: _selectedIndex == index
                      ? selectedThemeData.primaryColor
                      : selectedThemeData.canvasColor,
                ),
                title: Text(
                  _pages[index].title,
                  style: TextStyle(
                    color: _selectedIndex == index
                        ? selectedThemeData.primaryColor
                        : selectedThemeData.canvasColor,
                  ),
                ),
                selected: _selectedIndex == index,
                onTap: () {
                  setState(() {
                    _selectedIndex = index;
                    if (!ResponsiveWidget.isDesktop(context)) {
                      Navigator.pop(context); //Close drawer on mobile/tablet
                    }
                  });
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class PageData {
  final String title;
  final Widget page;

  /// Optional sidebar group (rendered as an expandable section).
  final String? group;

  const PageData({required this.title, required this.page, this.group});
}
