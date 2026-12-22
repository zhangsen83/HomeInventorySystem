import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/theme/theme.dart';
import 'widgets/intro_art.dart';

class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key, required this.onSignUp, required this.onLogIn});
  final VoidCallback onSignUp;
  final VoidCallback onLogIn;

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  static const _titles = [
    "Know what's in your kitchen",
    'Scan a receipt, skip the typing',
    'Use it before it goes off',
  ];
  static const _bodies = [
    'Fridge, freezer and shelves in one list.',
    'Snap your shopping receipt and Simpan adds the items for you.',
    'See what expires first and waste less money.',
  ];
  static const _arts = <Widget>[FridgeArt(), ReceiptArt(), UseFirstArt()];

  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _dots() => Semantics(
    label: 'Page ${_page + 1} of ${_titles.length}',
    excludeSemantics: true,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < _titles.length; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == _page ? 20 : 7,
            height: 7,
            decoration: BoxDecoration(
              color: i == _page ? AppColors.accent : AppColors.border,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final last = _page == _titles.length - 1;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: widget.onLogIn,
                  child: const Text('Log in'),
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _titles.length,
                  onPageChanged: (i) => setState(() => _page = i),
                  itemBuilder: (_, i) => LayoutBuilder(
                    builder: (context, box) => Column(
                      children: [
                        Expanded(
                          // Only the current page's art is built, keyed so it replays on arrival.
                          child: i == _page
                              ? KeyedSubtree(key: ValueKey(i), child: _arts[i])
                              : const SizedBox.shrink(),
                        ),
                        // Natural height normally; capped at 40% so large text scrolls instead of crushing the art.
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: box.maxHeight * 0.4,
                          ),
                          child: SingleChildScrollView(
                            child: Column(
                              children: [
                                Semantics(
                                  header: true,
                                  child: Text(
                                    _titles[i],
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.figtree(
                                      fontSize: 24,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.text,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _bodies[i],
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.figtree(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
              ),
              _dots(),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: last
                    ? widget.onSignUp
                    : () => MediaQuery.disableAnimationsOf(context)
                          ? _controller.jumpToPage(_page + 1)
                          : _controller.nextPage(
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeOut,
                            ),
                child: Text(last ? 'Sign up' : 'Next'),
              ),
              // Keeps the button block the same height on every page.
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: last
                    ? TextButton(
                        onPressed: widget.onLogIn,
                        child: const Text('I already have an account'),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
