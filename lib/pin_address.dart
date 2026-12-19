/// R5 (20 Dec 2026): what a 6-digit PIN code fills in by itself, worked out
/// from India Post's list of post offices for it: the State, the District
/// (as Simplek's LGD list spells it) and City/Town.
library;

import 'india_states.dart';

/// One post office returned by the PIN code lookup.
class PostOffice {
  const PostOffice(this.name, this.block, this.district, this.state);
  final String name, block, district, state;
}

/// "SHIMOGA" → "Shimoga", "ravindranagr-shimoga" → "Ravindranagr-Shimoga".
String titleCaseWords(String value) => value
    .trim()
    .toLowerCase()
    .replaceAllMapped(
      RegExp(r"(^|[\s\-(./])([a-z])"),
      (m) => '${m[1]}${m[2]!.toUpperCase()}',
    );

class PinAddress {
  const PinAddress({
    required this.state,
    required this.districts,
    required this.cities,
  });

  /// The state's name as in Simplek's list, or null when India Post's name
  /// isn't known.
  final String? state;

  /// The districts the PIN code covers, as Simplek's list spells them:
  /// usually one; two or more only for the rare PIN that crosses a district
  /// line (the person then chooses between these only). Empty when none
  /// could be matched (the person chooses from the full list).
  final List<String> districts;

  /// City/Town for each district in [districts].
  final Map<String, String> cities;

  /// The one district, when there's exactly one.
  String? get district => districts.length == 1 ? districts.single : null;

  /// City/Town for [district] (or the only district).
  String? cityFor([String? district]) => cities[district ?? this.district];

  /// Works out the address from [offices]. Uses the district list loaded by
  /// [IndiaDistricts]; a state with no list keeps India Post's district name
  /// (title-cased), as the person types the district there.
  static PinAddress from(List<PostOffice> offices) {
    String? mostCommon(Iterable<String> values) {
      final counts = <String, int>{};
      for (final value in values) {
        counts[value] = (counts[value] ?? 0) + 1;
      }
      if (counts.isEmpty) return null;
      return counts.entries
          .reduce((a, b) => b.value > a.value ? b : a)
          .key;
    }

    final state = mostCommon([
      for (final office in offices)
        if (stateNamed(office.state) != null) stateNamed(office.state)!.name,
    ]);
    if (state == null) {
      return const PinAddress(state: null, districts: [], cities: {});
    }
    final hasList = IndiaDistricts.of(state).isNotEmpty;
    String? lgd(String name) => hasList
        ? IndiaDistricts.match(state, name)
        : (name.trim().isEmpty || name.trim().toUpperCase() == 'NA'
              ? null
              : titleCaseWords(name));

    // Offices in this state, grouped by their district's LGD name.
    final byDistrict = <String, List<PostOffice>>{};
    for (final office in offices) {
      if (stateNamed(office.state)?.name != state) continue;
      final district = lgd(office.district);
      if (district == null) continue;
      (byDistrict[district] ??= []).add(office);
    }
    // Most offices first, so the likelier district leads a choice.
    final districts = byDistrict.keys.toList()
      ..sort((a, b) => byDistrict[b]!.length.compareTo(byDistrict[a]!.length));

    final cities = <String, String>{};
    for (final district in districts) {
      // The post offices' taluk or block, the one most of them share; when
      // India Post gives none ("NA"), the district headquarters, which
      // carries the district's name.
      final block = mostCommon([
        for (final office in byDistrict[district]!)
          if (office.block.trim().isNotEmpty &&
              office.block.trim().toUpperCase() != 'NA')
            office.block.trim(),
      ]);
      if (block == null) {
        cities[district] = district;
        continue;
      }
      // A block named after the district ("Shimoga") takes the district's
      // LGD spelling ("Shivamogga").
      final sameAsDistrict = hasList ? lgd(block) : null;
      cities[district] = sameAsDistrict == district
          ? district
          : titleCaseWords(block);
    }
    return PinAddress(state: state, districts: districts, cities: cities);
  }
}
