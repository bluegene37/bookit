// Gene - Nov, 04, 2026: Added Payments & Invoices tab navigation and service payment policy configuration
// Gene - December, 2, 2026: Deprecated unused duplicate wrapper (AdminShellScreen directly instantiates ServicesManagerTab)
export '../services_manager_tab.dart';

import 'package:flutter/material.dart';

import '../../../../models/business.dart';
import '../services_manager_tab.dart';

@Deprecated('Use ServicesManagerTab directly instead of ServicesTab.')
class ServicesTab extends StatelessWidget {
  final Business business;

  const ServicesTab({super.key, required this.business});

  @override
  Widget build(BuildContext context) {
    return ServicesManagerTab(business: business);
  }
}
