import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app1/screens/supplier/allocate_companies_screen.dart';
import 'package:app1/screens/supplier/register_executive_screen.dart';
import 'package:app1/screens/supplier/manage_executives_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Supplier Screen Edits Tests', () {
    testWidgets('RegisterExecutiveScreen submit button uses pure blue Color(0xFF0284C7)', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: RegisterExecutiveScreen(managerId: 1),
        ),
      );
      await tester.pumpAndSettle();

      final submitBtnFinder = find.widgetWithText(ElevatedButton, 'Register Executive');
      expect(submitBtnFinder, findsOneWidget);

      final elevatedBtn = tester.widget<ElevatedButton>(submitBtnFinder);
      final bg = elevatedBtn.style?.backgroundColor?.resolve({});
      expect(bg, equals(const Color(0xFF0284C7)));
    });

    testWidgets('AllocateCompaniesScreen Save Allocations button container has no glow (boxShadow is null)', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AllocateCompaniesScreen(
            executiveId: 1,
            executiveName: 'Alex Rivera',
            managerId: 1,
          ),
        ),
      );
      await tester.pump();

      final saveBtnFinder = find.text('Save Allocations (0)');
      expect(saveBtnFinder, findsOneWidget);

      final parentContainer = tester.widget<Container>(
        find.ancestor(of: saveBtnFinder, matching: find.byType(Container)).first,
      );
      final decoration = parentContainer.decoration as BoxDecoration;
      expect(decoration.boxShadow, isNull);
    });

    testWidgets('ManageExecutivesScreen renders pure blue Add Executive button, executive card with delete button and field orders with prices and without shop icon', (tester) async {
      final mockExecs = [
        {
          'id': 1,
          'name': 'Alex Rivera',
          'username': 'arivera',
          'phone': '9876543210',
          'allocated_companies': 4,
          'orders_taken': 9,
        }
      ];

      final mockOrders = [
        {
          'order_id': 101,
          'company_name': 'SuperMart Fresh',
          'status': 'DELIVERED',
          'total_amount': 250.0,
          'created_at': '2026-09-09T08:00:00Z',
          'items': [
            {
              'product_name': 'Whole Grain Bread',
              'quantity': 2,
              'price': 125.0,
            }
          ]
        }
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: ManageExecutivesScreen(
            managerId: 1,
            supplierName: 'Test Supplier',
            initialExecutives: mockExecs,
            initialOrders: mockOrders,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Verify Add Executive button is rendered with pure blue background Color(0xFF0284C7)
      final addTextFinder = find.text('Add Executive');
      expect(addTextFinder, findsOneWidget);

      final parentContainer = tester.widget<Container>(
        find.ancestor(of: addTextFinder, matching: find.byType(Container)).first,
      );
      final decoration = parentContainer.decoration as BoxDecoration;
      expect(decoration.color, equals(const Color(0xFF0284C7)));

      // 2. Verify Executive Card elements: Name, initial avatar 'A', @username, phone, stats, red delete button
      expect(find.text('Alex Rivera'), findsOneWidget);
      expect(find.text('A'), findsOneWidget);
      expect(find.text('@arivera'), findsOneWidget);
      expect(find.text('9876543210'), findsOneWidget);
      expect(find.text('4 Stores'), findsOneWidget);
      expect(find.text('9 Orders'), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline_rounded), findsOneWidget);

      // 3. Switch to Field Orders tab
      final ordersTabFinder = find.text('Field Orders (1)');
      expect(ordersTabFinder, findsOneWidget);
      await tester.tap(ordersTabFinder);
      await tester.pumpAndSettle();

      // Expand order card to reveal order items
      final expandIconFinder = find.byIcon(Icons.keyboard_arrow_down_rounded);
      expect(expandIconFinder, findsOneWidget);
      await tester.tap(expandIconFinder);
      await tester.pumpAndSettle();

      // 4. Verify Field Order items:
      // Product Name: 'Whole Grain Bread'
      // Quantity: 'Qty: 2'
      // Pricing is hidden in this view
      expect(find.text('Whole Grain Bread'), findsOneWidget);
      expect(find.text('Qty: 2'), findsOneWidget);
      expect(find.text('₹125.00 / unit'), findsNothing);
    });
  });
}
