part of 'main.dart';

// C16 (change request 13 Dec 2026): the welcome tour. Four swipeable screens
// before login and sign-up the first time the phone app is opened (and after
// Clear storage); again from More → Help → Take the tour. The web login page
// shows the same four points beside the form on wide screens. The pictures
// are drawn in Simplek's own style from the app's sample business, Malnad
// Kitchen (made-up customers, no real account numbers).

abstract final class WelcomeTour {
  static const _key = 'welcome_tour_seen';

  static Future<bool> seen() async =>
      (await SharedPreferences.getInstance()).getBool(_key) ?? false;

  static Future<void> markSeen() async =>
      (await SharedPreferences.getInstance()).setBool(_key, true);

  /// Heading and line of each screen (the change request's own words).
  static const slides = [
    (
      'Make an invoice in a minute',
      'GST tax invoices or plain invoices. Prices, taxes and round-off are '
          'worked out for you.',
    ),
    (
      'Share on WhatsApp, get paid by UPI',
      'Send the PDF in one tap. Your customer scans the QR and pays the exact '
          'amount.',
    ),
    (
      'Know who owes you',
      "See what's still to collect on the home screen. Record cash, UPI or "
          'bank payments in seconds.',
    ),
    (
      'Ready for your accountant',
      'Everything your accountant needs, without sharing your password.',
    ),
  ];

  /// The four things an accountant gets (screen 4).
  static const accountantTiles = [
    ('GST', 'GSTR-1 report', 'B2B and B2C, checked before you file'),
    ('TALLY', 'TallyPrime export', 'Sales and receipts, ready to import'),
    ('XLS', 'Excel and PDF reports', 'Any period, customer or item'),
    ('CA', 'A login for your accountant', 'View-only, remove any time'),
  ];
}

class WelcomeTourPage extends StatefulWidget {
  const WelcomeTourPage({super.key, this.onFinished});

  /// Before login: called with true for Start free (sign-up), false for
  /// Skip or "I already have an account". Null when opened from More → Help
  /// (the page then just closes).
  final ValueChanged<bool>? onFinished;

  @override
  State<WelcomeTourPage> createState() => _WelcomeTourPageState();
}

class _WelcomeTourPageState extends State<WelcomeTourPage> {
  final _pages = PageController();
  int _index = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _finish(bool signup) async {
    await WelcomeTour.markSeen();
    if (!mounted) return;
    if (widget.onFinished != null) {
      widget.onFinished!(signup);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  void _next() => _pages.nextPage(
    duration: const Duration(milliseconds: 280),
    curve: Curves.easeOutCubic,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final last = _index == WelcomeTour.slides.length - 1;
    final fromMenu = widget.onFinished == null;
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
                  child: Row(
                    children: [
                      const Expanded(child: _Wordmark()),
                      if (!last)
                        TextButton(
                          key: const ValueKey('tour-skip'),
                          onPressed: () => _finish(false),
                          child: const Text('Skip'),
                        )
                      else if (fromMenu)
                        IconButton(
                          tooltip: 'Close',
                          onPressed: () => _finish(false),
                          icon: const Icon(Icons.close),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _pages,
                    itemCount: WelcomeTour.slides.length,
                    onPageChanged: (index) => setState(() => _index = index),
                    itemBuilder: (context, index) {
                      final (title, line) = WelcomeTour.slides[index];
                      return LayoutBuilder(
                        builder: (context, box) => SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                height: (box.maxHeight * 0.56).clamp(
                                  220.0,
                                  400.0,
                                ),
                                child: _TourPicture(index),
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(8, 20, 8, 0),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      title,
                                      style: fraunces(
                                        27,
                                        theme.colorScheme.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      line,
                                      style: theme.textTheme.bodyLarge
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                            height: 1.5,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        label:
                            'Screen ${_index + 1} of ${WelcomeTour.slides.length}',
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (var i = 0; i < WelcomeTour.slides.length; i++)
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 3.5,
                                ),
                                width: i == _index ? 22 : 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: i == _index
                                      ? SimplekColors.orange
                                      : theme.colorScheme.outlineVariant,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (!last)
                        FilledButton(
                          key: const ValueKey('tour-next'),
                          onPressed: _next,
                          child: const Text('Next'),
                        )
                      else if (fromMenu)
                        FilledButton(
                          onPressed: () => _finish(false),
                          child: const Text('Done'),
                        )
                      else ...[
                        FilledButton(
                          key: const ValueKey('tour-start-free'),
                          onPressed: () => _finish(true),
                          child: const Text('Start free'),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton(
                          key: const ValueKey('tour-have-account'),
                          onPressed: () => _finish(false),
                          child: const Text('I already have an account'),
                        ),
                        // R16: the sample business, with no sign-up.
                        TextButton.icon(
                          key: const ValueKey('tour-demo'),
                          onPressed: DemoMode.open,
                          icon: const Icon(Icons.play_circle_outline),
                          label: const Text('Try the demo'),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'First 50 invoices free · No card needed',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The web login page on wide screens: the tour's four points beside the
/// form.
class WelcomeTourPoints extends StatelessWidget {
  const WelcomeTourPoints({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const icons = [
      Icons.receipt_long_outlined,
      Icons.qr_code_2,
      Icons.account_balance_wallet_outlined,
      Icons.verified_outlined,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (index, (title, line)) in WelcomeTour.slides.indexed) ...[
          if (index > 0) const SizedBox(height: 22),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconTile(icons[index], tone: TileTone.sky, size: 44),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: fraunces(20, theme.colorScheme.onSurface),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      line,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 22),
        Text(
          'First 50 invoices free · No card needed',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// The login form, with the tour's points beside it on wide web screens.
class _LoginFrame extends StatelessWidget {
  const _LoginFrame({
    required this.wide,
    required this.top,
    required this.child,
  });
  final bool wide;
  final double top;
  final Widget child;

  @override
  Widget build(BuildContext context) => wide
      ? Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 440, child: child),
            const SizedBox(width: 56),
            SizedBox(
              width: 400,
              child: Padding(
                padding: EdgeInsets.only(top: top + 20),
                child: const WelcomeTourPoints(),
              ),
            ),
          ],
        )
      : ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: child,
        );
}

// The four pictures. ---------------------------------------------------------

class _TourPicture extends StatelessWidget {
  const _TourPicture(this.index);
  final int index;

  static const _backgrounds = [
    [Color(0xFFFFF1E8), Color(0xFFFFE2CF)],
    [Color(0xFFE8F5FF), Color(0xFFCDEBFF)],
    [SimplekColors.navy, SimplekColors.navy2],
    [Color(0xFFEEF6EA), Color(0xFFD9EFD0)],
  ];

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _backgrounds[index],
        ),
      ),
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.all(16),
      // Drawn on white cards whatever the app's theme, like the real PDF.
      child: Theme(
        data: simplekTheme(Brightness.light),
        child: switch (index) {
          0 => const _InvoicePicture(),
          1 => const _SharePicture(),
          2 => const _HomePicture(),
          _ => const _AccountantPicture(),
        },
      ),
    ),
  );
}

Widget _tourChip(String text, {Color? dot}) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(12),
    boxShadow: const [
      BoxShadow(color: Color(0x330B1A33), blurRadius: 14, offset: Offset(0, 6)),
    ],
  ),
  child: Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (dot != null) ...[
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
      ],
      Text(text, style: inter(12.5, FontWeight.w600, SimplekColors.navy)),
    ],
  ),
);

Widget _tourCard({required Widget child, EdgeInsets? padding}) => Container(
  padding: padding ?? const EdgeInsets.all(12),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(14),
    boxShadow: const [
      BoxShadow(color: Color(0x140B1A33), blurRadius: 16, offset: Offset(0, 4)),
    ],
  ),
  child: child,
);

class _InvoicePicture extends StatelessWidget {
  const _InvoicePicture();

  @override
  Widget build(BuildContext context) {
    final small = inter(8.5, FontWeight.w500, SimplekColors.slate);
    Widget row(String a, String b, String c, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              a,
              style: bold
                  ? inter(9, FontWeight.w700, SimplekColors.navy)
                  : small,
            ),
          ),
          SizedBox(width: 34, child: Text(b, style: small)),
          SizedBox(
            width: 58,
            child: Text(
              c,
              textAlign: TextAlign.right,
              style: bold
                  ? inter(9, FontWeight.w700, SimplekColors.navy)
                  : small,
            ),
          ),
        ],
      ),
    );
    return Stack(
      children: [
        Positioned(
          left: 6,
          right: 6,
          top: 26,
          child: Transform.rotate(
            angle: -0.05,
            child: _tourCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'MALNAD KITCHEN',
                    style: inter(11, FontWeight.w800, SimplekColors.navy),
                  ),
                  Text('GSTIN 29EMLPS9051L1Z1 · Shivamogga', style: small),
                  const SizedBox(height: 6),
                  Container(
                    color: SimplekColors.navy,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    child: Text(
                      'TAX INVOICE  ·  INV/2026-27/28',
                      style: inter(8.5, FontWeight.w700, Colors.white),
                    ),
                  ),
                  const SizedBox(height: 4),
                  row('Item', 'GST', 'Amount', bold: true),
                  for (var i = 1; i <= 4; i++)
                    row('Catering item $i', '5%', '₹699.99'),
                  const Divider(height: 8),
                  row('CGST @ 2.5%', '', '₹133.32'),
                  row('SGST @ 2.5%', '', '₹133.32'),
                  row('Round off', '', '₹0.08'),
                  Container(
                    margin: const EdgeInsets.only(top: 3),
                    color: SimplekColors.navy,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Total payable',
                            style: inter(9, FontWeight.w700, Colors.white),
                          ),
                        ),
                        Text(
                          '₹5,600.00',
                          style: inter(9, FontWeight.w700, Colors.white),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(right: 0, top: 0, child: _tourChip('GST or plain invoice')),
        Positioned(
          left: 0,
          bottom: 0,
          child: _tourChip('CGST + SGST worked out', dot: SimplekColors.orange),
        ),
      ],
    );
  }
}

class _SharePicture extends StatelessWidget {
  const _SharePicture();

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned(
        left: 18,
        right: 0,
        top: 0,
        child: _tourCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: SimplekColors.grey,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: SimplekColors.danger,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'PDF',
                        style: inter(10, FontWeight.w800, Colors.white),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Ravi_Invoice_INV-2026-27-28.pdf',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: inter(
                              12,
                              FontWeight.w600,
                              SimplekColors.navy,
                            ),
                          ),
                          Text(
                            '1 page',
                            style: inter(
                              11,
                              FontWeight.w400,
                              SimplekColors.slate,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Amount due: ₹5,600.00\nPlease pay using the UPI QR on the '
                'invoice.',
                style: inter(12, FontWeight.w500, SimplekColors.navy),
              ),
            ],
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 24,
        bottom: 44,
        child: Transform.rotate(
          angle: -0.03,
          child: _tourCard(
            child: Row(
              children: [
                QrImageView(
                  data: 'upi://pay?pa=malnadkitchen@upi&am=5600.00&cu=INR',
                  size: 70,
                  padding: EdgeInsets.zero,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Scan to pay through UPI',
                        style: inter(12, FontWeight.w700, SimplekColors.navy2),
                      ),
                      Text(
                        'Amount: ₹5,600.00',
                        style: inter(11, FontWeight.w500, SimplekColors.slate),
                      ),
                      Text(
                        'UPI ID: malnadkitchen@upi',
                        style: inter(11, FontWeight.w500, SimplekColors.slate),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      Positioned(
        left: 0,
        bottom: 0,
        child: _tourChip(
          'UPI QR with the amount filled in',
          dot: SimplekColors.skyText,
        ),
      ),
    ],
  );
}

class _HomePicture extends StatelessWidget {
  const _HomePicture();

  @override
  Widget build(BuildContext context) {
    final muted = inter(10, FontWeight.w500, SimplekColors.skyLine);
    Widget tile(String label, String value) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: SimplekColors.navy2,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: muted),
            Text(value, style: inter(13, FontWeight.w700, Colors.white)),
          ],
        ),
      ),
    );
    return Stack(
      children: [
        Positioned(
          left: 10,
          right: 10,
          top: 0,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: SimplekColors.navyDeep,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: SimplekColors.darkLine),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('To collect', style: muted),
                Text(
                  '₹19,800.00',
                  style: inter(24, FontWeight.w800, Colors.white),
                ),
                Text(
                  'from 3 unpaid invoices',
                  style: inter(10.5, FontWeight.w600, SimplekColors.sky),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    tile('Total sales', '₹27,550.00'),
                    const SizedBox(width: 8),
                    tile('Invoices', '5'),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: SimplekColors.orange,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    '+  New invoice',
                    style: inter(12, FontWeight.w700, SimplekColors.navy),
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Sri Lakshmi Stores',
                              style: inter(
                                11.5,
                                FontWeight.w600,
                                SimplekColors.navy,
                              ),
                            ),
                            Text(
                              'INV/2026-27/24 · 19 Nov',
                              style: inter(
                                10,
                                FontWeight.w400,
                                SimplekColors.slate,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '₹10,600.21',
                        style: inter(11.5, FontWeight.w700, SimplekColors.navy),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              _tourChip('Paid', dot: SimplekColors.skyText),
              _tourChip('Part paid', dot: SimplekColors.orange),
              _tourChip('Overdue', dot: SimplekColors.danger),
            ],
          ),
        ),
      ],
    );
  }
}

class _AccountantPicture extends StatelessWidget {
  const _AccountantPicture();

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    physics: const NeverScrollableScrollPhysics(),
    child: Column(
      children: [
        for (final (index, (badge, title, line))
            in WelcomeTour.accountantTiles.indexed) ...[
          if (index > 0) const SizedBox(height: 8),
          _tourCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: SimplekColors.skyTint,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    badge,
                    style: inter(10.5, FontWeight.w800, SimplekColors.navy2),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: inter(13, FontWeight.w700, SimplekColors.navy),
                      ),
                      Text(
                        line,
                        style: inter(11, FontWeight.w400, SimplekColors.slate),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.check_circle,
                  color: Color(0xFF16A34A),
                  size: 22,
                ),
              ],
            ),
          ),
        ],
      ],
    ),
  );
}
