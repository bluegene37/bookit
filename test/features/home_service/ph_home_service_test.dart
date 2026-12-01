// Gene - Dec, 01, 2026: Comprehensive verification suite for Philippine Home Service Car Wash & Home Service Massage
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bookit/core/constants/demo_data.dart';
import 'package:bookit/core/constants/supabase_config.dart';
import 'package:bookit/features/booking_engine/domain/slot_calculator.dart';
import 'package:bookit/features/booking_engine/presentation/steps/client_intake_step.dart';
import 'package:bookit/features/booking_engine/presentation/steps/slot_time_picker_step.dart';
import 'package:bookit/features/booking_engine/presentation/widgets/home_service_location_section.dart';
import 'package:bookit/features/booking_engine/providers/booking_wizard_provider.dart';
import 'package:bookit/models/booking.dart';
import 'package:bookit/models/business.dart';
import 'package:bookit/models/business_staff.dart';
import 'package:bookit/models/service_address.dart';
import 'package:bookit/services/booking_service.dart';
import 'package:bookit/services/business_service.dart';
import 'package:bookit/services/payment_service.dart';
import 'package:bookit/services/supabase_service.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = _TestHttpOverrides();
  });

  setUp(() {
    SupabaseConfig.debugSimulateReleaseMode = false;
    SupabaseService.resetToDefaultData();
  });

  tearDown(() {
    SupabaseConfig.debugSimulateReleaseMode = false;
  });

  group('ServiceAddress & HomeServiceGeoHelper (PH Metro Manila)', () {
    test('ServiceAddress detects completeness, condo/hotel property types, and summary', () {
      const incomplete = ServiceAddress(
        propertyType: 'Condominium',
        unitOrHouseNo: 'Unit 14B Tower 2',
        buildingOrSubdivision: 'One Serendra',
        city: 'Taguig',
      );
      expect(incomplete.isComplete, isFalse);
      expect(incomplete.isCondoOrHotel, isTrue);

      const complete = ServiceAddress(
        propertyType: 'Condominium',
        unitOrHouseNo: 'Unit 14B Tower 2 • Slot B2-18',
        buildingOrSubdivision: 'One Serendra',
        barangay: 'Brgy. Fort Bonifacio',
        city: 'Taguig',
        landmark: 'Beside High Street South Gate',
        latitude: 14.5502,
        longitude: 121.0537,
      );
      expect(complete.isComplete, isTrue);
      expect(
        complete.singleLineSummary,
        'Unit 14B Tower 2 • Slot B2-18, One Serendra, Brgy. Fort Bonifacio, Taguig',
      );

      final roundTrip = ServiceAddress.fromJson(complete.toJson());
      expect(roundTrip.propertyType, 'Condominium');
      expect(roundTrip.barangay, 'Brgy. Fort Bonifacio');
      expect(roundTrip.landmark, 'Beside High Street South Gate');
      expect(roundTrip.latitude, 14.5502);
    });

    test('HomeServiceGeoHelper computes Haversine distances, tiered mobilization fees, and coverage', () {
      const serviceArea = {
        'covered_cities': ['Makati', 'Taguig', 'BGC', 'Quezon City'],
        'free_radius_km': 3.0,
        'max_radius_km': 18.0,
        'base_travel_fee': 0.0,
        'per_km_fee': 25.0,
        'max_travel_fee': 350.0,
        'default_travel_fee': 100.0,
      };

      // Makati Ayala (14.5547, 121.0244) -> BGC High Street (14.5502, 121.0507) ~ 2.9 km
      final distBgc = HomeServiceGeoHelper.distanceKm(
        14.5547,
        121.0244,
        14.5502,
        121.0507,
      );
      expect(distBgc, inInclusiveRange(2.5, 3.2));

      // Makati -> Fairview QC (14.7145, 121.0598) ~ 18.2 km
      final distFairview = HomeServiceGeoHelper.distanceKm(
        14.5547,
        121.0244,
        14.7145,
        121.0598,
      );
      expect(distFairview, greaterThan(17.5));

      expect(
        HomeServiceGeoHelper.calculateTravelFee(
          distanceKm: 2.5,
          serviceAreaConfig: serviceArea,
        ),
        0.0,
      );
      expect(
        HomeServiceGeoHelper.calculateTravelFee(
          distanceKm: 6.4, // 4 extra km ceil * 25 = 100
          serviceAreaConfig: serviceArea,
        ),
        100.0,
      );
      expect(
        HomeServiceGeoHelper.calculateTravelFee(
          distanceKm: 30.0, // capped at 350
          serviceAreaConfig: serviceArea,
        ),
        350.0,
      );

      expect(
        HomeServiceGeoHelper.isWithinCoverage(
          distanceKm: 2.8,
          city: 'Makati',
          serviceAreaConfig: serviceArea,
        ),
        isTrue,
      );
      expect(
        HomeServiceGeoHelper.isWithinCoverage(
          distanceKm: 45.0,
          city: 'Cavite',
          serviceAreaConfig: serviceArea,
        ),
        isFalse,
      );
    });
  });

  group('Model Serialization & PH Templates / Storefronts', () {
    test('Business, BusinessStaff, and Booking round-trip home-service fields cleanly', () {
      final biz = Business.fromJson({
        'id': 'biz-ph-1',
        'owner_id': 'owner-1',
        'name': 'KintabGo Home Car Wash PH',
        'slug': 'kintabgo',
        'category': 'Automotive & Detailing',
        'booking_model': 'slot_based',
        'fulfillment_mode': 'home_service',
        'service_area': {
          'covered_cities': ['Makati', 'BGC'],
          'max_radius_km': 15.0,
          'travel_buffer_minutes': 30,
        },
        'settings': {'currency': 'PHP'},
      });
      expect(biz.isHomeService, isTrue);
      expect(biz.supportsHomeService, isTrue);
      expect(biz.timezone, 'Asia/Manila');
      expect(biz.travelBufferMinutes, 30);
      expect(biz.requiresManualPaymentVerification, isTrue);
      expect(biz.toJson()['fulfillment_mode'], 'home_service');

      final staff = BusinessStaff.fromJson({
        'id': 'stf-ph-1',
        'business_id': 'biz-ph-1',
        'name': 'Ate Marites Villanueva, LMT',
        'gender': 'female',
        'accepted_client_genders': 'female_and_couples',
        'verification_status': 'verified',
        'verified_badges': ['Gov ID Verified', 'NBI Cleared', 'DOH LMT'],
        'equipment_tags': ['Fresh Linens', 'Waterless / Condo-Safe'],
        'vehicle_type': 'Motorcycle',
        'vehicle_plate': 'MC-5510',
        'languages': ['Tagalog', 'English'],
      });
      expect(staff.isVerified, isTrue);
      expect(staff.isCondoSafe, isTrue);
      expect(staff.genderDisplayLabel, 'Female');
      expect(staff.toJson()['vehicle_plate'], 'MC-5510');

      final pin = Booking.generateArrivalPin();
      expect(pin.length, 4);
      expect(int.tryParse(pin), inInclusiveRange(1000, 9999));

      final booking = Booking.fromJson({
        'id': '00000000-0000-4000-8000-000000000999',
        'business_id': 'biz-ph-1',
        'client_id': '00000000-0000-4000-8000-000000000003',
        'booking_model': 'slot_based',
        'status': 'en_route',
        'payment_status': 'pending_verification',
        'total_price': 750.0,
        'currency': 'PHP',
        'fulfillment_type': 'home_service',
        'service_address': {
          'property_type': 'Condominium',
          'unit_or_house_no': 'Unit 9C',
          'building_or_subdivision': 'Jazz Residences',
          'barangay': 'Brgy. Bel-Air',
          'city': 'Makati',
          'landmark': 'Across Reposo Gate',
        },
        'travel_fee': 100.0,
        'arrival_pin': pin,
        'safety_status': 'checked_in_safe',
        'inspection_photos': {'before_note': '360 photos saved'},
        'created_at': '2026-12-01T10:00:00.000Z',
      });
      expect(booking.isHomeService, isTrue);
      expect(booking.isEnRoute, isTrue);
      expect(booking.isPendingPaymentVerification, isTrue);
      expect(booking.parsedServiceAddress.city, 'Makati');
      expect(booking.toJson()['arrival_pin'], pin);
      expect(booking.toJson()['travel_fee'], 100.0);
    });

    test('BusinessService exposes both PH home-service templates and demo storefronts', () async {
      final svc = BusinessService();
      final templates = await svc.getTemplates();
      expect(
        templates.any((t) => t.slug == 'ph-home-service-car-wash'),
        isTrue,
      );
      expect(templates.any((t) => t.slug == 'ph-home-service-massage'), isTrue);

      final businesses = await svc.getBusinesses();
      final kintab = businesses.firstWhere(
        (b) => b.name == 'KintabGo Home Car Wash PH',
      );
      final alaga = businesses.firstWhere(
        (b) => b.name == 'AlagaHome Massage & Hilot PH',
      );

      expect(kintab.isHomeService, isTrue);
      expect(kintab.currency, 'PHP');
      expect(alaga.isHomeService, isTrue);
      expect(alaga.showGenderFilter, isTrue);

      final kintabCrew = await svc.getStaff(kintab.id);
      expect(kintabCrew.length, 3);
      expect(kintabCrew.every((s) => s.isVerified), isTrue);

      final alagaTherapists = await svc.getStaff(alaga.id);
      expect(alagaTherapists.length, 3);
      expect(alagaTherapists.where((s) => s.gender == 'female').length, 2);
    });
  });

  group('SlotCalculator Home Service Travel Buffer', () {
    test('Adds travelBufferMinutes on top of bufferMinutes for home-service bookings', () {
      final alaga = DemoData.freshBusinesses.firstWhere(
        (b) => b.slug == 'alagahome-massage-hilot-ph',
      );
      final staff = DemoData.freshStaff.firstWhere(
        (s) => s.businessId == alaga.id,
      );
      final monday = DateTime(2026, 12, 7); // Monday (09:00-23:00)

      final existing = [
        Booking(
          id: 'bk-travel-1',
          businessId: alaga.id,
          clientId: DemoData.clientUserId,
          staffId: staff.id,
          bookingModel: 'slot_based',
          startTime: DateTime(2026, 12, 7, 10, 0),
          endTime: DateTime(2026, 12, 7, 11, 0),
          status: 'confirmed',
          totalPrice: 650.0,
          currency: 'PHP',
          createdAt: DateTime(2026, 12, 1),
        ),
      ];

      final slots = SlotCalculator.calculateAvailableSlots(
        business: alaga,
        date: monday,
        existingBookings: existing,
        customDurationMinutes: 60,
        filterStaffId: staff.id,
        staffMember: staff,
      );

      // 10:00-11:00 + 15 min buffer + 30 min travel buffer = blocked until 11:45 -> 11:30 unavailable, 12:00 available
      final slot1130 = slots.firstWhere(
        (s) => s.startTime == DateTime(2026, 12, 7, 11, 30),
      );
      final slot1200 = slots.firstWhere(
        (s) => s.startTime == DateTime(2026, 12, 7, 12, 0),
      );
      expect(slot1130.isAvailable, isFalse);
      expect(slot1200.isAvailable, isTrue);
    });
  });

  group('BookingWizardNotifier & BookingNotifier Home Service Lifecycle', () {
    test('Enforces PH address & coverage, calculates mobilization fee, and executes PIN + Safety + Verify lifecycle', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final kintab = DemoData.freshBusinesses.firstWhere(
        (b) => b.slug == 'kintabgo-home-car-wash-ph',
      );
      final washSrv = DemoData.freshServices.firstWhere(
        (s) => s.businessId == kintab.id,
      ); // 380 PHP, 150 deposit
      final crew = DemoData.freshStaff.firstWhere(
        (s) => s.businessId == kintab.id,
      );

      final wizard = container.read(bookingWizardProvider(kintab).notifier);
      wizard.selectService(washSrv);
      wizard.nextStep();
      wizard.selectStaff(crew);
      wizard.selectSlot(
        TimeSlot(
          startTime: DateTime(2026, 12, 10, 10, 0),
          endTime: DateTime(2026, 12, 10, 10, 45),
          isAvailable: true,
        ),
      );
      wizard.nextStep();
      expect(container.read(bookingWizardProvider(kintab)).currentStep, 2);

      // Step 2 blocked until PH address is complete and within coverage
      wizard.updateIntakeResponses({
        'valuables_and_inspection_waiver': true,
      }, hasMissingRequired: false);
      expect(wizard.canProceedToNextStep, isFalse);

      // Out of coverage address stays blocked
      wizard.updateServiceAddress(
        const ServiceAddress(
          propertyType: 'House / Subdivision',
          unitOrHouseNo: 'Blk 1 Lot 2',
          buildingOrSubdivision: 'Distant Estates',
          barangay: 'Brgy. San Jose',
          city: 'Davao City',
          landmark: 'Near City Hall',
          latitude: 7.1907,
          longitude: 125.4553,
        ),
      );
      expect(
        container.read(bookingWizardProvider(kintab)).isOutOfCoverage,
        isTrue,
      );
      expect(wizard.canProceedToNextStep, isFalse);

      // Valid Makati address within 3km free radius -> travelFee = 0, total = 380
      wizard.updateServiceAddress(
        const ServiceAddress(
          propertyType: 'Condominium',
          unitOrHouseNo: 'Unit 8A • Slot B2-10',
          buildingOrSubdivision: 'Jazz Residences',
          barangay: 'Brgy. Bel-Air',
          city: 'Makati',
          landmark: 'Beside Nicanor Garcia Gate',
          latitude: 14.5600,
          longitude: 121.0280,
        ),
      );
      expect(
        container.read(bookingWizardProvider(kintab)).isOutOfCoverage,
        isFalse,
      );
      expect(container.read(bookingWizardProvider(kintab)).travelFee, 0.0);
      expect(
        container.read(bookingWizardProvider(kintab)).calculateTotalPrice(),
        380.0,
      );
      expect(wizard.canProceedToNextStep, isTrue);

      // Submit via GCash -> requires verification -> status 'pending' & paymentStatus 'pending_verification'
      wizard.selectPaymentMethod('gcash');
      wizard.updatePaymentReference('9018472615243');
      wizard.updatePaymentSender('Alex Reyes (0917-555-0199)');
      final paymentSvc = container.read(paymentServiceProvider);
      final ok = await wizard.proceedToPaymentAndConfirm(paymentSvc);
      expect(ok, isTrue);

      final created = container
          .read(bookingWizardProvider(kintab))
          .completedBooking!;
      expect(created.isHomeService, isTrue);
      expect(created.arrivalPin, isNotNull);
      expect(created.arrivalPin!.length, 4);
      expect(created.status, 'pending');
      expect(created.paymentStatus, 'pending_verification');

      final bookingsNotifier = container.read(bookingsProvider.notifier);

      // 1. Owner verifies GCash ref
      await bookingsNotifier.verifyManualPayment(
        bookingId: created.id,
        approve: true,
      );
      var latest = container
          .read(bookingsProvider)
          .firstWhere((b) => b.id == created.id);
      expect(latest.status, 'confirmed');
      expect(latest.paymentStatus, 'deposit_paid');
      expect(latest.amountPaid, 150.0);
      expect(latest.amountDue, 230.0);

      // 2. Crew marks En Route & Arrived
      await bookingsNotifier.markEnRoute(created.id);
      latest = container
          .read(bookingsProvider)
          .firstWhere((b) => b.id == created.id);
      expect(latest.status, 'en_route');
      expect(latest.enRouteAt, isNotNull);

      await bookingsNotifier.markArrived(created.id);
      latest = container
          .read(bookingsProvider)
          .firstWhere((b) => b.id == created.id);
      expect(latest.status, 'arrived');
      expect(latest.arrivedAt, isNotNull);

      // 3. Wrong Arrival PIN is rejected
      final wrongOk = await bookingsNotifier.verifyPinAndStartHomeService(
        bookingId: created.id,
        enteredPin: '0000',
      );
      expect(wrongOk, isFalse);
      expect(
        container
            .read(bookingsProvider)
            .firstWhere((b) => b.id == created.id)
            .status,
        'arrived',
      );

      // 4. Correct Arrival PIN starts service with Safe Check-In & inspection note
      final rightOk = await bookingsNotifier.verifyPinAndStartHomeService(
        bookingId: created.id,
        enteredPin: created.arrivalPin!,
        markSafeCheckIn: true,
        beforePhotos: const {'before_note': '360° photos verified clean'},
      );
      expect(rightOk, isTrue);
      latest = container
          .read(bookingsProvider)
          .firstWhere((b) => b.id == created.id);
      expect(latest.status, 'in_service');
      expect(latest.safetyStatus, 'checked_in_safe');
      expect(
        latest.inspectionPhotos['before_note'],
        '360° photos verified clean',
      );

      // 5. Safe check-out completes booking
      await bookingsNotifier.completeHomeService(
        bookingId: created.id,
        afterPhotos: const {'after_note': 'Spotless finish verified'},
      );
      latest = container
          .read(bookingsProvider)
          .firstWhere((b) => b.id == created.id);
      expect(latest.status, 'completed');
      expect(latest.safetyStatus, 'checked_out_safe');
      expect(latest.checkedOutAt, isNotNull);

      // 6. Safety SOS logs incident status
      await bookingsNotifier.triggerSafetySos(
        bookingId: created.id,
        reporterRole: 'staff',
        notes: 'Test safety escalation',
      );
      latest = container
          .read(bookingsProvider)
          .firstWhere((b) => b.id == created.id);
      expect(latest.safetyStatus, 'sos_triggered');
    });
  });

  group('Responsive Widget Tests (375x812 & 320x640 @ 1.5x)', () {
    testWidgets(
      'HomeServiceLocationSection renders condo advisory cleanly at 320px @ 1.5x without overflow',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 640));
        addTearDown(() async => tester.binding.setSurfaceSize(null));

        final kintab = DemoData.freshBusinesses.firstWhere(
          (b) => b.slug == 'kintabgo-home-car-wash-ph',
        );
        ServiceAddress captured = const ServiceAddress(
          propertyType: 'Condominium',
        );

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
                child: Scaffold(
                  body: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: HomeServiceLocationSection(
                      business: kintab,
                      initialAddress: captured,
                      travelFee: 100,
                      isOutOfCoverage: false,
                      distanceKm: 4.2,
                      showMapPicker: true,
                      onAddressChanged: (addr) => captured = addr,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.textContaining('Condo Parking Notice'), findsOneWidget);
        expect(find.textContaining('Mobilization Fee'), findsOneWidget);
      },
    );

    testWidgets(
      'SlotTimePickerStep filters massage therapists by gender preference cleanly',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(375, 812));
        addTearDown(() async => tester.binding.setSurfaceSize(null));

        final alaga = DemoData.freshBusinesses.firstWhere(
          (b) => b.slug == 'alagahome-massage-hilot-ph',
        );
        final therapists = DemoData.freshStaff
            .where((s) => s.businessId == alaga.id)
            .toList();
        String? genderFilter;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: StatefulBuilder(
                  builder: (context, setState) => Padding(
                    padding: const EdgeInsets.all(16),
                    child: SlotTimePickerStep(
                      business: alaga,
                      staffList: therapists,
                      existingBookings: const [],
                      selectedDate: DateTime(2026, 12, 7),
                      selectedSlot: null,
                      selectedStaff: null,
                      genderFilter: genderFilter,
                      onGenderFilterChanged: (g) =>
                          setState(() => genderFilter = g),
                      onDateSelected: (_) {},
                      onSlotSelected: (_) {},
                      onStaffSelected: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Therapist Gender Preference'), findsOneWidget);

        // Scroll horizontal staff ListView past the "Any ..." chip to inspect therapist chips at 375px
        // Gene - Dec, 01, 2026: Drag horizontal ListView viewport instead of off-screen chip center to avoid hit-test miss warnings when filter changes preserve scroll offset.
        // await tester.drag(find.textContaining('Any Licensed Therapist'), const Offset(-450, 0));
        // await tester.pumpAndSettle();
        await tester.drag(find.byType(ListView).first, const Offset(-260, 0));
        await tester.pumpAndSettle();
        expect(find.text('Ate Marites Villanueva, LMT'), findsOneWidget);

        await tester.tap(find.text('Female'));
        await tester.pumpAndSettle();
        // await tester.drag(find.textContaining('Any Licensed Therapist'), const Offset(-450, 0));
        // await tester.pumpAndSettle();
        if (find.text('Ate Marites Villanueva, LMT').evaluate().isEmpty) {
          await tester.drag(find.byType(ListView).first, const Offset(-260, 0));
          await tester.pumpAndSettle();
        }
        expect(find.text('Ate Marites Villanueva, LMT'), findsOneWidget);
        expect(find.text('Paolo Navarro, LMT'), findsNothing);

        await tester.tap(find.text('Male'));
        await tester.pumpAndSettle();
        // await tester.drag(find.textContaining('Any Licensed Therapist'), const Offset(-450, 0));
        // await tester.pumpAndSettle();
        if (find.text('Paolo Navarro, LMT').evaluate().isEmpty) {
          await tester.drag(find.byType(ListView).first, const Offset(-260, 0));
          await tester.pumpAndSettle();
        }
        expect(find.text('Paolo Navarro, LMT'), findsOneWidget);
        expect(find.text('Ate Marites Villanueva, LMT'), findsNothing);
      },
    );

    testWidgets(
      'ClientIntakeStep enforces PH Massage contraindication blocker & non-sexual therapeutic waiver',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(900, 1200));
        addTearDown(() async => tester.binding.setSurfaceSize(null));

        final alaga = DemoData.freshBusinesses.firstWhere(
          (b) => b.slug == 'alagahome-massage-hilot-ph',
        );
        final massageSrv = DemoData.freshServices.firstWhere(
          (s) => s.businessId == alaga.id,
        );
        bool? latestBlocker;
        String latestNotes = '';

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: ClientIntakeStep(
                  business: alaga,
                  service: massageSrv,
                  initialNotes: '',
                  onNotesChanged: (n) => latestNotes = n,
                  onBlockerChanged: (b) => latestBlocker = b,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Trigger fever/infection blocker
        final blockerSwitch = find.byType(Switch).first;
        await tester.ensureVisible(blockerSwitch);
        await tester.tap(blockerSwitch);
        await tester.pumpAndSettle();
        expect(latestBlocker, isTrue);

        // Sign therapeutic policy waiver
        final waiverCheckbox = find.byType(Checkbox).first;
        await tester.ensureVisible(waiverCheckbox);
        await tester.tap(waiverCheckbox);
        await tester.pumpAndSettle();
        expect(latestNotes, contains('Acknowledged & Signed'));
      },
    );
  });

  group('SQL Migration & Master Setup Contracts (PH Home Service)', () {
    test('Migration and master_setup.sql include KYC vault, safety incidents, RPCs, timezone slots, and PH templates', () {
      final migration = File(
        'supabase/migrations/20261201000001_ph_home_service_carwash_massage.sql',
      ).readAsStringSync();
      final masterSetup = File('supabase/master_setup.sql').readAsStringSync();

      for (final sql in [migration, masterSetup]) {
        expect(
          sql,
          contains('CREATE TABLE IF NOT EXISTS public.staff_kyc_documents'),
        );
        expect(
          sql,
          contains('CREATE TABLE IF NOT EXISTS public.safety_incidents'),
        );
        expect(sql, contains('verify_manual_payment'));
        expect(sql, contains('trigger_safety_sos'));
        expect(sql, contains('AT TIME ZONE v_timezone'));
        expect(sql, contains('ph-home-service-car-wash'));
        expect(sql, contains('ph-home-service-massage'));
        expect(sql, contains('kyc-documents'));
        expect(sql, contains('booking-evidence'));
      }
    });
  });
}

class _TestHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _MockHttpClient();
}

class _MockHttpClient extends Fake implements HttpClient {
  @override
  bool autoUncompress = true;
  @override
  Duration idleTimeout = const Duration(seconds: 15);
  @override
  String? userAgent;
  @override
  Future<HttpClientRequest> getUrl(Uri url) async =>
      _MockHttpClientRequest(url);
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _MockHttpClientRequest(url);
  @override
  void close({bool force = false}) {}
}

class _MockHttpClientRequest extends Fake implements HttpClientRequest {
  final Uri url;
  _MockHttpClientRequest(this.url);

  @override
  final HttpHeaders headers = _MockHttpHeaders();
  @override
  bool followRedirects = true;
  @override
  int maxRedirects = 5;
  @override
  int contentLength = 0;
  @override
  bool persistentConnection = true;
  @override
  bool bufferOutput = true;
  @override
  void add(List<int> data) {}
  @override
  void write(Object? obj) {}
  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.drain<void>();
  @override
  Future<HttpClientResponse> close() async => _MockHttpClientResponse(url);
}

class _MockHttpHeaders extends Fake implements HttpHeaders {
  final bool isJson;
  _MockHttpHeaders({this.isJson = false});
  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {}
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}
  @override
  void forEach(void Function(String name, List<String> values) action) {
    if (isJson) {
      action(HttpHeaders.contentTypeHeader, [
        'application/json; charset=utf-8',
      ]);
    }
  }
}

final List<int> _jsonBytes = utf8.encode(
  '{"lat":"14.5547","lon":"121.0244","display_name":"Makati, Metro Manila","address":{"city":"Makati","state":"Metro Manila"}}',
);
final List<int> _searchJsonBytes = utf8.encode(
  '[{"lat":"14.5547","lon":"121.0244","display_name":"Makati, Metro Manila","address":{"city":"Makati","state":"Metro Manila"}}]',
);
const _transparentPngBytes = <int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
];

class _MockHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  final Uri url;
  late final bool _isJson = url.host.contains('nominatim');
  late final List<int> _bodyBytes = _isJson
      ? (url.path.contains('search') ? _searchJsonBytes : _jsonBytes)
      : _transparentPngBytes;

  _MockHttpClientResponse(this.url);

  @override
  int get statusCode => 200;
  @override
  String get reasonPhrase => 'OK';
  @override
  int get contentLength => _bodyBytes.length;
  @override
  bool get isRedirect => false;
  @override
  bool get persistentConnection => true;
  @override
  List<RedirectInfo> get redirects => const [];
  @override
  late final HttpHeaders headers = _MockHttpHeaders(isJson: _isJson);
  @override
  List<Cookie> get cookies => const [];
  @override
  X509Certificate? get certificate => null;
  @override
  HttpConnectionInfo? get connectionInfo => null;
  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;
  @override
  Future<HttpClientResponse> redirect([
    String? method,
    Uri? url,
    bool? followLoops,
  ]) => Future.value(this);
  @override
  Future<Socket> detachSocket() => throw UnsupportedError('detachSocket');
  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.value(_bodyBytes).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
}
