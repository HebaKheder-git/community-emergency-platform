// lib/screens/marketplaces_screen.dart

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/filter_dropdown.dart';
import '../models/marketplace.dart';
import 'marketplace_detail_screen.dart';

// ════════════════════════════════════════════════════════════════════════════
// MarketplacesScreen
//
// Shown when "Marketplaces" is tapped in the bottom navigation bar.
// Features:
//  • Joined two-pill filter bar ("Select product category" | "Select
//    location") opening bottom-sheet pickers, plus a standalone funnel
//    icon button that opens both filters at once in a single sheet
//  • Both filters are combined with AND logic — a marketplace must match
//    the selected category AND the selected location to show up
//    ("All" matches everything for that filter)
//  • Live "Showing Total X marketplace" counter that updates as filters
//    change
//  • Scrollable 3-column grid of marketplace cards. Each card shows the
//    marketplace's image if it has one, otherwise the red toolbox/bell
//    placeholder icon from the Figma
//  • Tapping a card opens [MarketplaceDetailScreen] for that marketplace
// ════════════════════════════════════════════════════════════════════════════

class MarketplacesScreen extends StatefulWidget {
  // CHANGED — no more selectedNavIndex/onNavTap params. This screen used
  // to render its own Scaffold + bottom nav bar (as if it were a
  // standalone pushed route) and needed those to keep that nav bar in
  // sync. Now it's just body content living inside HomeScreen's
  // IndexedStack — HomeScreen owns the Scaffold, the nav bar, and all tab
  // switching. See home_screen.dart for the new structure.
  const MarketplacesScreen({super.key});

  @override
  State<MarketplacesScreen> createState() => _MarketplacesScreenState();
}

class _MarketplacesScreenState extends State<MarketplacesScreen> {
  ProductCategory? _selectedCategory;
  MarketLocation? _selectedLocation;

  List<Marketplace> get _filteredMarketplaces {
    return mockMarketplaces.where((market) {
      final matchesCategory = _selectedCategory == null ||
          _selectedCategory == ProductCategory.all ||
          market.category == _selectedCategory;
      final matchesLocation = _selectedLocation == null ||
          _selectedLocation == MarketLocation.all ||
          market.location == _selectedLocation;
      return matchesCategory && matchesLocation;
    }).toList();
  }

  void _openCombinedFilterSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        // Local copies so the sheet can preview changes, then commit them
        // to the screen state via "Apply".
        ProductCategory? tempCategory = _selectedCategory;
        MarketLocation? tempLocation = _selectedLocation;

        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: AppColors.borderGrey,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const Text('Filter by', style: AppTextStyles.fieldLabel),
                    const SizedBox(height: 16),
                    Text('Product category',
                        style: AppTextStyles.fieldLabel
                            .copyWith(fontSize: 13, color: AppColors.textGrey)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: ProductCategory.values.map((cat) {
                        final isSelected = tempCategory == cat ||
                            (tempCategory == null && cat == ProductCategory.all);
                        return ChoiceChip(
                          label: Text(cat.label),
                          selected: isSelected,
                          selectedColor: AppColors.primaryRed,
                          backgroundColor: AppColors.background,
                          labelStyle: TextStyle(
                            color: isSelected
                                ? Colors.white
                                : AppColors.textDark,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: BorderSide(
                              color: isSelected
                                  ? AppColors.primaryRed
                                  : AppColors.borderGrey,
                            ),
                          ),
                          onSelected: (_) =>
                              setSheetState(() => tempCategory = cat),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 20),
                    Text('Location',
                        style: AppTextStyles.fieldLabel
                            .copyWith(fontSize: 13, color: AppColors.textGrey)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: MarketLocation.values.map((loc) {
                        final isSelected = tempLocation == loc ||
                            (tempLocation == null && loc == MarketLocation.all);
                        return ChoiceChip(
                          label: Text(loc.label),
                          selected: isSelected,
                          selectedColor: AppColors.primaryRed,
                          backgroundColor: AppColors.background,
                          labelStyle: TextStyle(
                            color: isSelected
                                ? Colors.white
                                : AppColors.textDark,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: BorderSide(
                              color: isSelected
                                  ? AppColors.primaryRed
                                  : AppColors.borderGrey,
                            ),
                          ),
                          onSelected: (_) =>
                              setSheetState(() => tempLocation = loc),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.textDark,
                              side: const BorderSide(
                                  color: AppColors.borderGrey),
                              padding:
                                  const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(28),
                              ),
                            ),
                            onPressed: () {
                              setSheetState(() {
                                tempCategory = ProductCategory.all;
                                tempLocation = MarketLocation.all;
                              });
                            },
                            child: const Text('Reset'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryRed,
                              foregroundColor: Colors.white,
                              padding:
                                  const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(28),
                              ),
                            ),
                            onPressed: () {
                              setState(() {
                                _selectedCategory = tempCategory;
                                _selectedLocation = tempLocation;
                              });
                              Navigator.pop(sheetContext);
                            },
                            child: const Text('Apply'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final results = _filteredMarketplaces;

    // CHANGED — no more Scaffold/bottomNavigationBar here; HomeScreen owns
    // those now (see home_screen.dart). This just returns the filter bar +
    // grid as a plain Container, filling whatever space HomeScreen's
    // IndexedStack gives it.
    return Container(
      color: const Color(0xFFF0F0F0),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Filter bar ─────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
              child: Row(
                children: [
                  const Text(
                    'Filter:',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: AppColors.borderGrey),
                      ),
                      child: Row(
                        children: [
                          FilterDropdown<ProductCategory>(
                            placeholder: 'Select product category',
                            value: _selectedCategory,
                            options: ProductCategory.values,
                            labelBuilder: (c) => c.label,
                            onChanged: (c) =>
                                setState(() => _selectedCategory = c),
                          ),
                          Container(
                            width: 1,
                            height: 22,
                            color: AppColors.borderGrey,
                          ),
                          FilterDropdown<MarketLocation>(
                            placeholder: 'Select location',
                            value: _selectedLocation,
                            options: MarketLocation.values,
                            labelBuilder: (l) => l.label,
                            onChanged: (l) =>
                                setState(() => _selectedLocation = l),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: _openCombinedFilterSheet,
                    child: const Icon(
                      Icons.filter_alt_outlined,
                      size: 28,
                      color: AppColors.primaryRed,
                    ),
                  ),
                ],
              ),
            ),

            // ── Result counter ───────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
              child: RichText(
                text: TextSpan(
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textGrey,
                  ),
                  children: [
                    const TextSpan(text: 'Showing Total '),
                    TextSpan(
                      text: '${results.length}',
                      style: const TextStyle(
                        color: Color(0xFFE8902E),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const TextSpan(text: ' marketplace'),
                  ],
                ),
              ),
            ),

            // ── Grid ──────────────────────────────────────────────────────
            Expanded(
              child: results.isEmpty
                  ? Center(
                      child: Text(
                        'No marketplaces match these filters.',
                        style: AppTextStyles.subtitle,
                        textAlign: TextAlign.center,
                      ),
                    )
                  // CHANGED — taller cells (childAspectRatio lowered from
                  // 0.72 to 0.66) and tighter spacing so the image + 3
                  // lines of text actually fit inside each cell instead of
                  // overflowing it. The card itself (below) is also now
                  // self-fitting, so this ratio is a good default rather
                  // than a hard requirement.
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                      itemCount: results.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 16,
                        crossAxisSpacing: 12,
                        childAspectRatio: 0.66,
                      ),
                      itemBuilder: (context, index) {
                        return _MarketplaceCard(marketplace: results[index]);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// Marketplace grid card
//
// CHANGED — rebuilt to size itself to whatever the grid cell gives it
// instead of assuming a fixed pixel budget:
//   • The image is no longer forced to a 1:1 AspectRatio. Instead it takes
//     a fixed *share* (flex) of the card's actual height, so it scales
//     with the cell on every screen size.
//   • The text block below it is wrapped in a FittedBox. Normally it
//     renders at full size; if a given device/cell is ever too small for
//     the three lines of text, the block scales down as a whole instead
//     of throwing a "RenderFlex overflowed" error. This is what was
//     causing the previous cards to not fit — a fixed childAspectRatio
//     couldn't guarantee enough room for the image + 2-line name +
//     category + 2-line location on narrower phones.
// ════════════════════════════════════════════════════════════════════════════

class _MarketplaceCard extends StatelessWidget {
  final Marketplace marketplace;

  const _MarketplaceCard({required this.marketplace});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => MarketplaceDetailScreen(marketplace: marketplace),
          ),
        );
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Image — takes a fixed share of the card's height.
          Expanded(
            flex: 6,
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.disabledRed,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.primaryRed, width: 1.2),
                image: marketplace.imageUrl != null
                    ? DecorationImage(
                        image: NetworkImage(marketplace.imageUrl!),
                        fit: BoxFit.cover,
                      )
                    : null,
              ),
              alignment: Alignment.center,
              // Placeholder icon — only shown when there is no image,
              // matching the toolbox/bell glyph from the Figma.
              child: marketplace.imageUrl == null
                  ? const Icon(
                      Icons.handyman_outlined,
                      size: 26,
                      color: AppColors.primaryRed,
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 4),
          // Text block — self-fitting via LayoutBuilder + FittedBox.
          Expanded(
            flex: 5,
            child: LayoutBuilder(
              builder: (context, constraints) {
                return FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    width: constraints.maxWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          marketplace.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryRed,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          marketplace.category.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textDark,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(top: 1.5),
                              child: Icon(Icons.location_on,
                                  size: 10, color: AppColors.textGrey),
                            ),
                            const SizedBox(width: 2),
                            Expanded(
                              child: Text(
                                marketplace.locationLabel,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: AppColors.textGrey,
                                  height: 1.15,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}