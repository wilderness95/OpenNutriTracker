import 'package:flutter/material.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Ends a list of what the phone found while the network is still asked.
class SearchingOnlineRow extends StatelessWidget {
  const SearchingOnlineRow({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    identifier: 'add-meal-searching-online',
    container: true,
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Flexible(child: Text(S.of(context).searchingOnlineLabel)),
        ],
      ),
    ),
  );
}
