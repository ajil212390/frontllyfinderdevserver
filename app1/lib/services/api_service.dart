// Barrel file — re-exports all domain service classes so existing screens
// that import 'api_service.dart' and call ApiService.xxx() continue to
// compile without any changes.
//
// The monolithic ApiService class is replaced by focused service classes:
//   AuthService    — auth/login/register/password
//   ProductService — products, categories, units, import
//   CompanyService — companies, company categories
//   SupplierService— supplier search/connect/onboard/bills/dashboard
//   ChatService    — conversations, messages, orders via chat
//   ExecutiveService — executive CRUD, allocation, orders
//   ManagerService — manager CRUD, dashboard
//   AdminService   — admin overview, companies, users, products

export 'base_service.dart' show BaseService;
export 'auth_service.dart' show AuthService;
export 'product_service.dart' show ProductService;
export 'company_service.dart' show CompanyService;
export 'supplier_service.dart' show SupplierService;
export 'chat_service.dart' show ChatService;
export 'executive_service.dart' show ExecutiveService;
export 'manager_service.dart' show ManagerService;
export 'admin_service.dart' show AdminService;
export 'commitment_service.dart' show CommitmentService;
export '../models/commitment.dart'
    show BillCommitment, CommitmentItem, CommitmentMode;
export 'fcm_service.dart' show FcmService;
export 'wallet_service.dart'
    show WalletService, UserRole, WalletTransaction, TokenType;

// ---------------------------------------------------------------------------
// LEGACY SHIM — keeps screens that still call ApiService.someMethod() working.
// Screens can be migrated to the specific service classes over time.
// ---------------------------------------------------------------------------

import '../models/product.dart';
import '../models/commitment.dart';
import 'base_service.dart';
import 'auth_service.dart';
import 'product_service.dart';
import 'company_service.dart';
import 'supplier_service.dart';
import 'chat_service.dart';
import 'executive_service.dart';
import 'manager_service.dart';
import 'admin_service.dart';
import 'commitment_service.dart';
import 'fcm_service.dart';
import 'wallet_service.dart';

/// Legacy facade — all methods delegate to the appropriate focused service.
class ApiService {
  static String get baseUrl => BaseService.baseUrl;
  static Future<void> syncFcmToken() => FcmService.syncFcmToken();

  // ── Products ──────────────────────────────────────────────────────────────
  static Future<List<Product>> fetchProducts({int? companyId}) =>
      ProductService.fetchProducts(companyId: companyId);
  static Future<List<String>> fetchCategories() =>
      ProductService.fetchCategories();
  static Future<List<Map<String, dynamic>>> fetchMainCategories() =>
      ProductService.fetchMainCategories();
  static Future<List<Map<String, dynamic>>> fetchSubcategories({
    int? mainCategoryId,
  }) => ProductService.fetchSubcategories(mainCategoryId: mainCategoryId);
  static Future<List<Map<String, dynamic>>> fetchCategoriesMap() =>
      ProductService.fetchCategoriesMap();
  static Future<List<Map<String, dynamic>>> fetchUnitsMap() =>
      ProductService.fetchUnitsMap();
  static Future<void> removeCompanyImportedProduct(int customerProductId) =>
      ProductService.removeCompanyImportedProduct(customerProductId);
  static Future<Product> createProduct(
    Product product, {
    int? categoryId,
    int? unitId,
  }) => ProductService.createProduct(
    product,
    categoryId: categoryId,
    unitId: unitId,
  );
  static Future<Product> updateProduct(
    int id,
    Product product, {
    int? categoryId,
    int? unitId,
  }) => ProductService.updateProduct(
    id,
    product,
    categoryId: categoryId,
    unitId: unitId,
  );
  static Future<void> deleteProduct(int id) => ProductService.deleteProduct(id);

  // ── Companies ─────────────────────────────────────────────────────────────
  static Future<List<Map<String, dynamic>>> fetchCompanies() =>
      CompanyService.fetchCompanies();
  static Future<List<Map<String, dynamic>>> fetchCompanyCategories() =>
      CompanyService.fetchCompanyCategories();
  static Future<List<Map<String, dynamic>>> fetchCompanyImages(int companyId) =>
      CompanyService.fetchCompanyImages(companyId);
  static Future<List<Map<String, dynamic>>> uploadCompanyImages({
    required List<String> filePaths,
  }) => CompanyService.uploadCompanyImages(filePaths: filePaths);
  static Future<List<Map<String, dynamic>>> deleteCompanyImage(int imageId) =>
      CompanyService.deleteCompanyImage(imageId);

  // ── Auth ──────────────────────────────────────────────────────────────────
  static Future<Map<String, dynamic>> registerUser({
    required String name,
    required String email,
    required String password,
    required String companyName,
    required String companyPhone,
  }) => AuthService.registerUser(
    name: name,
    email: email,
    password: password,
    companyName: companyName,
    companyPhone: companyPhone,
  );
  static Future<Map<String, dynamic>> loginUser({
    required String username,
    required String password,
  }) => AuthService.loginUser(username: username, password: password);
  static Future<Map<String, dynamic>> registerEndUser({
    required String username,
    required String password,
    String? email,
    String? phone,
  }) => AuthService.registerEndUser(
    username: username,
    password: password,
    email: email,
    phone: phone,
  );
  static Future<Map<String, dynamic>> loginEndUser({
    required String username,
    required String password,
  }) => AuthService.loginEndUser(username: username, password: password);
  static Future<List<Map<String, dynamic>>> fetchEndUserStoreBillsSummary(
    int enduserId,
  ) => AuthService.fetchEndUserStoreBillsSummary(enduserId);
  static Future<int?> getOrCreateEndUserForCompany({
    int? companyId,
    required String companyName,
    required String companyPhone,
    String? companyEmail,
  }) => AuthService.getOrCreateEndUserForCompany(
    companyId: companyId,
    companyName: companyName,
    companyPhone: companyPhone,
    companyEmail: companyEmail,
  );
  static Future<Map<String, dynamic>> loginSupplier({
    required String username,
    required String password,
  }) => AuthService.loginSupplier(username: username, password: password);
  static Future<Map<String, dynamic>> updateCompany({
    required int userId,
    String? companyName,
    String? companyPhone,
    String? companyGstNumber,
    int? companyCategoryId,
    String? logoFilePath,
    bool removeLogo = false,
  }) => AuthService.updateCompany(
    userId: userId,
    companyName: companyName,
    companyPhone: companyPhone,
    companyGstNumber: companyGstNumber,
    companyCategoryId: companyCategoryId,
    logoFilePath: logoFilePath,
    removeLogo: removeLogo,
  );
  static Future<Map<String, dynamic>?> fetchSupplierProfile({
    int? supplierUserId,
  }) => AuthService.fetchSupplierProfile(supplierUserId: supplierUserId);
  static Future<Map<String, dynamic>> updateSupplierProfile({
    int? supplierUserId,
    String? supplierName,
    String? phone,
    String? email,
    String? address,
    String? gstNumber,
    String? logoFilePath,
    bool removeLogo = false,
  }) => AuthService.updateSupplierProfile(
    supplierUserId: supplierUserId,
    supplierName: supplierName,
    phone: phone,
    email: email,
    address: address,
    gstNumber: gstNumber,
    logoFilePath: logoFilePath,
    removeLogo: removeLogo,
  );
  static Future<Map<String, dynamic>> changePassword({
    required int userId,
    required String currentPassword,
    required String newPassword,
  }) => AuthService.changePassword(
    userId: userId,
    currentPassword: currentPassword,
    newPassword: newPassword,
  );

  // ── Admin ─────────────────────────────────────────────────────────────────
  static Future<Map<String, dynamic>> fetchAdminOverview() =>
      AdminService.fetchAdminOverview();
  static Future<List<Map<String, dynamic>>> fetchAdminCompanies() =>
      AdminService.fetchAdminCompanies();
  static Future<List<Map<String, dynamic>>> fetchAdminUsers() =>
      AdminService.fetchAdminUsers();
  static Future<List<Map<String, dynamic>>> fetchAdminProducts() =>
      AdminService.fetchAdminProducts();
  static Future<Map<String, dynamic>> fetchAdminUserProducts(int userId) =>
      AdminService.fetchAdminUserProducts(userId);
  static Future<Map<String, dynamic>> fetchCustomerSupplierOverview(
    int userId,
  ) => AdminService.fetchCustomerSupplierOverview(userId);
  static Future<Map<String, dynamic>> fetchAdminCompanyProducts(
    int companyId,
  ) async => AdminService.fetchAdminCompanyProducts(companyId);
  static Future<List<Map<String, dynamic>>> fetchAdminSuppliers({
    int? companyId,
    int? connected,
  }) => AdminService.fetchAdminSuppliers(
    companyId: companyId,
    connected: connected,
  );

  // ── Supplier ──────────────────────────────────────────────────────────────
  static Future<Map<String, dynamic>?> searchSupplierGlobally({
    String? phone,
    String? gstn,
  }) => SupplierService.searchSupplierGlobally(phone: phone, gstn: gstn);
  static Future<Map<String, dynamic>?> searchLocalSupplier({
    String? phone,
    String? gstn,
    int? companyUserId,
  }) => SupplierService.searchLocalSupplier(
    phone: phone,
    gstn: gstn,
    companyUserId: companyUserId,
  );
  static Future<List<Map<String, dynamic>>> getAvailableSuppliers({
    int? companyUserId,
    String? query,
  }) => SupplierService.getAvailableSuppliers(
    companyUserId: companyUserId,
    query: query,
  );
  static Future<Map<String, dynamic>> onboardSupplier(
    Map<String, dynamic> supplierData,
  ) => SupplierService.onboardSupplier(supplierData);
  static Future<Map<String, dynamic>> connectSupplier(
    int supplierId,
    int companyUserId,
  ) => SupplierService.connectSupplier(supplierId, companyUserId);
  static Future<List<Map<String, dynamic>>> fetchSupplierBills(
    int supplierUserId,
  ) => SupplierService.fetchSupplierBills(supplierUserId);
  static Future<Map<String, dynamic>> fetchSupplierDashboard(
    int supplierUserId,
  ) => SupplierService.fetchSupplierDashboard(supplierUserId);
  static Future<List<Map<String, dynamic>>> getProductSuppliers(
    int productId,
  ) => SupplierService.getProductSuppliers(productId);
  static Future<List<Map<String, dynamic>>> searchGlobalProducts({
    String query = '',
    int? mainCategoryId,
    int? subCategoryId,
    String? sort,
  }) => SupplierService.searchGlobalProducts(
    query: query,
    mainCategoryId: mainCategoryId,
    subCategoryId: subCategoryId,
    sort: sort,
  );
  static Future<List<Map<String, dynamic>>> fetchSupplierMyProducts() =>
      SupplierService.fetchSupplierMyProducts();
  static Future<Map<String, dynamic>> sendSupplierConnectionRequest(
    int supplierUserId,
  ) => SupplierService.sendSupplierConnectionRequest(supplierUserId);
  static Future<Map<String, dynamic>> respondSupplierConnectionRequest({
    required int conversationId,
    required String action,
  }) => SupplierService.respondSupplierConnectionRequest(
    conversationId: conversationId,
    action: action,
  );
  static Future<Map<String, dynamic>> fetchSupplierCatalogForImport(
    int supplierIdentifier, {
    int page = 1,
    int pageSize = 100,
    bool preview = false,
  }) => SupplierService.fetchSupplierCatalogForImport(
    supplierIdentifier,
    page: page,
    pageSize: pageSize,
    preview: preview,
  );
  static Future<Map<String, dynamic>> importSupplierProducts({
    required int supplierIdentifier,
    required List<int> productIds,
  }) => SupplierService.importSupplierProducts(
    supplierIdentifier: supplierIdentifier,
    productIds: productIds,
  );
  static Future<Map<String, dynamic>> disconnectSupplier(
    int supplierIdentifier,
  ) => SupplierService.disconnectSupplier(supplierIdentifier);
  static Future<Map<String, dynamic>> deactivateMappingProduct(
    int mappingProductId,
  ) => SupplierService.deactivateMappingProduct(mappingProductId);
  static Future<Map<String, dynamic>> reactivateMappingProduct(
    int mappingProductId,
  ) => SupplierService.reactivateMappingProduct(mappingProductId);
  static Future<Map<String, dynamic>> fetchCompanySupplierMappings({
    bool includeInactive = false,
    int page = 1,
  }) => SupplierService.fetchCompanySupplierMappings(
    includeInactive: includeInactive,
    page: page,
  );
  static Future<Map<String, dynamic>> fetchCompanyMappingProducts(
    int mappingId, {
    bool includeInactive = false,
    int page = 1,
  }) => SupplierService.fetchCompanyMappingProducts(
    mappingId,
    includeInactive: includeInactive,
    page: page,
  );
  static Future<Map<String, dynamic>> addCompanyMappingProduct({
    required int mappingId,
    required int supplierProductId,
  }) => SupplierService.addCompanyMappingProduct(
    mappingId: mappingId,
    supplierProductId: supplierProductId,
  );
  static Future<Map<String, dynamic>> setCompanySupplierMappingActive({
    required int mappingId,
    required bool active,
  }) => SupplierService.setCompanySupplierMappingActive(
    mappingId: mappingId,
    active: active,
  );
  static Future<Map<String, dynamic>> previewSupplierBillsExcel({
    required List<int> fileBytes,
    required String fileName,
  }) => SupplierService.previewSupplierBillsExcel(
    fileBytes: fileBytes,
    fileName: fileName,
  );
  static Future<Map<String, dynamic>> submitSupplierBillsRows({
    required List<Map<String, dynamic>> rows,
  }) => SupplierService.submitSupplierBillsRows(rows: rows);
  static Future<Map<String, dynamic>> uploadSupplierBillsExcel({
    required List<int> fileBytes,
    required String fileName,
  }) => SupplierService.uploadSupplierBillsExcel(
    fileBytes: fileBytes,
    fileName: fileName,
  );
  static Future<Map<String, dynamic>> fetchSupplierPendingExcelBills() =>
      SupplierService.fetchSupplierPendingExcelBills();

  // ── Chat ──────────────────────────────────────────────────────────────────
  static Future<List<dynamic>> getCompanyConversations(int companyId) =>
      ChatService.getCompanyConversations(companyId);
  static Future<List<dynamic>> getCompanyExecutiveConversations(
    int companyId,
  ) => ChatService.getCompanyExecutiveConversations(companyId);
  static Future<List<dynamic>> getSupplierDirectConversations(
    int supplierUserId,
  ) => ChatService.getSupplierDirectConversations(supplierUserId);
  static Future<List<dynamic>> getEndUserConversations(int enduserId) =>
      ChatService.getEndUserConversations(enduserId);
  static Future<List<dynamic>> getExecutiveConversations(int executiveId) =>
      ChatService.getExecutiveConversations(executiveId);
  static Future<List<dynamic>> getConversationMessages(
    int conversationId, {
    String? senderType,
    bool markRead = true,
  }) => ChatService.getConversationMessages(
    conversationId,
    senderType: senderType,
    markRead: markRead,
  );
  static Future<Map<String, dynamic>?> getConversationDetails({
    int? conversationId,
    int? companyId,
    int? enduserId,
    int? executiveId,
  }) => ChatService.getConversationDetails(
    conversationId: conversationId,
    companyId: companyId,
    enduserId: enduserId,
    executiveId: executiveId,
  );
  static Future<int?> sendChatMessage({
    required int companyId,
    int? enduserId,
    int? executiveId,
    int? supplierUserId,
    required String senderType,
    int? conversationId,
    String? textContent,
    String? audioFilePath,
    String? imageFilePath,
    int? duration,
    String? waveform,
  }) => ChatService.sendChatMessage(
    companyId: companyId,
    enduserId: enduserId,
    executiveId: executiveId,
    supplierUserId: supplierUserId,
    senderType: senderType,
    conversationId: conversationId,
    textContent: textContent,
    audioFilePath: audioFilePath,
    imageFilePath: imageFilePath,
    duration: duration,
    waveform: waveform,
  );
  static Future<bool> sendOrderMessage({
    required int companyId,
    int? enduserId,
    int? executiveId,
    int? conversationId,
    required List<Map<String, dynamic>> cartItems,
    int? buyerCompanyId,
    String? note,
    String? senderType,
  }) => ChatService.sendOrderMessage(
    companyId: companyId,
    enduserId: enduserId,
    executiveId: executiveId,
    conversationId: conversationId,
    cartItems: cartItems,
    buyerCompanyId: buyerCompanyId,
    note: note,
    senderType: senderType,
  );
  static Future<Map<String, dynamic>?> getOrCreateCompanyBuyerProfile({
    required int companyId,
    String? companyName,
  }) => ChatService.getOrCreateCompanyBuyerProfile(
    companyId: companyId,
    companyName: companyName,
  );
  static Future<bool> deleteChatMessage(int messageId, {String? senderType}) =>
      ChatService.deleteChatMessage(messageId, senderType: senderType);
  static Future<List<dynamic>> getSupplierMonitoredConversations(
    int supplierUserId,
  ) => ChatService.getSupplierMonitoredConversations(supplierUserId);
  static Future<List<dynamic>> getManagerMonitoredConversations(
    int managerId,
  ) => ChatService.getManagerMonitoredConversations(managerId);
  static Future<bool> updateOrderStatus(int messageId, String status) =>
      ChatService.updateOrderStatus(messageId, status);
  static Future<bool> deleteConversations(List<int> conversationIds) =>
      ChatService.deleteConversations(conversationIds);
  static Future<List<dynamic>> fetchEnduserOrders(int enduserId) =>
      ChatService.fetchEnduserOrders(enduserId);
  static Future<List<dynamic>> fetchCompanyOrders(int companyId) =>
      ChatService.fetchCompanyOrders(companyId);

  // ── Executive ─────────────────────────────────────────────────────────────
  static Future<Map<String, dynamic>> loginSupplierExecutive({
    required String username,
    required String password,
  }) => ExecutiveService.loginSupplierExecutive(
    username: username,
    password: password,
  );
  static Future<Map<String, dynamic>> registerSupplierExecutive({
    required int managerId,
    required String name,
    required String username,
    required String password,
    required String phone,
  }) => ExecutiveService.registerSupplierExecutive(
    managerId: managerId,
    name: name,
    username: username,
    password: password,
    phone: phone,
  );
  static Future<List<dynamic>> fetchSupplierExecutives(int managerId) =>
      ExecutiveService.fetchSupplierExecutives(managerId);
  static Future<bool> allocateCompanyToExecutive({
    required int executiveId,
    required List<int> companyIds,
  }) => ExecutiveService.allocateCompanyToExecutive(
    executiveId: executiveId,
    companyIds: companyIds,
  );
  static Future<Map<String, dynamic>?> getExecutiveForSupplier(
    int supplierUserId,
  ) => ExecutiveService.getExecutiveForSupplier(supplierUserId);
  static Future<List<dynamic>> fetchAllocatedCompanies(int executiveId) =>
      ExecutiveService.fetchAllocatedCompanies(executiveId);
  static Future<bool> placeExecutiveOrder({
    required int executiveId,
    required int companyId,
    required int supplierId,
    required List<Map<String, dynamic>> items,
    required double? latitude,
    required double? longitude,
  }) => ExecutiveService.placeExecutiveOrder(
    executiveId: executiveId,
    companyId: companyId,
    supplierId: supplierId,
    items: items,
    latitude: latitude,
    longitude: longitude,
  );
  static Future<List<dynamic>> fetchSupplierManagerOrders(int managerId) =>
      ExecutiveService.fetchSupplierManagerOrders(managerId);
  static Future<List<dynamic>> fetchAllSupplierFieldOrders(
    int supplierUserId,
  ) => ExecutiveService.fetchAllSupplierFieldOrders(supplierUserId);
  static Future<List<dynamic>> fetchManagerConnectedCompanies(int managerId) =>
      ExecutiveService.fetchManagerConnectedCompanies(managerId);
  static Future<List<dynamic>> fetchExecutiveOrders(int executiveId) =>
      ExecutiveService.fetchExecutiveOrders(executiveId);
  static Future<bool> updateExecutiveOrderStatus(int orderId, String status) =>
      ExecutiveService.updateExecutiveOrderStatus(orderId, status);
  static Future<bool> deleteSupplierExecutive(int executiveId) =>
      ExecutiveService.deleteSupplierExecutive(executiveId);
  static Future<bool> deleteExecutiveOrders(List<int> orderIds) =>
      ExecutiveService.deleteExecutiveOrders(orderIds);
  static Future<bool> deleteExecutiveOrder(int orderId) =>
      ExecutiveService.deleteExecutiveOrder(orderId);

  // ── Manager ───────────────────────────────────────────────────────────────
  static Future<Map<String, dynamic>> registerSupplierManager({
    required int supplierUserId,
    required String managerName,
    required String managerUsername,
    required String managerPassword,
    String managerPhone = '',
    String managerArea = '',
  }) => ManagerService.registerSupplierManager(
    supplierUserId: supplierUserId,
    managerName: managerName,
    managerUsername: managerUsername,
    managerPassword: managerPassword,
    managerPhone: managerPhone,
    managerArea: managerArea,
  );
  static Future<Map<String, dynamic>> loginSupplierManager({
    required String username,
    required String password,
  }) => ManagerService.loginSupplierManager(
    username: username,
    password: password,
  );
  static Future<List<dynamic>> fetchSupplierManagers(int supplierUserId) =>
      ManagerService.fetchSupplierManagers(supplierUserId);
  static Future<Map<String, dynamic>?> fetchManagerDashboard(int managerId) =>
      ManagerService.fetchManagerDashboard(managerId);
  static Future<bool> deleteSupplierManager(int managerId) =>
      ManagerService.deleteSupplierManager(managerId);

  // ── Commitments ────────────────────────────────────────────────────────────
  static Future<BillCommitment> saveCommitment({
    required String billNo,
    int? billId,
    int? companyId,
    int? supplierId,
    bool chargeCompanyWallet = false,
    required String previousDueDate,
    required String newDueDate,
    required int extensionDays,
    required String narration,
  }) => CommitmentService.saveCommitment(
    billNo: billNo,
    billId: billId,
    companyId: companyId,
    supplierId: supplierId,
    chargeCompanyWallet: chargeCompanyWallet,
    previousDueDate: previousDueDate,
    newDueDate: newDueDate,
    extensionDays: extensionDays,
    narration: narration,
  );

  static Future<List<BillCommitment>> fetchBillCommitments(
    String billNo, {
    int? billId,
  }) => CommitmentService.fetchBillCommitments(billNo, billId: billId);

  // ── EndUser & Company Wallet & Coin Confirmation ──────────────────────────
  static Future<Map<String, dynamic>?> fetchEndUserWallet(
    int enduserId, {
    int? companyId,
  }) => ChatService.fetchEndUserWallet(enduserId, companyId: companyId);
  static Future<Map<String, dynamic>?> fetchCompanyWallet(int companyId) =>
      ChatService.fetchCompanyWallet(companyId);
  static Future<Map<String, dynamic>> confirmOrderBill(
    int messageId, {
    int? requiredCoins,
  }) => ChatService.confirmOrderBill(messageId, requiredCoins: requiredCoins);
  static Future<Map<String, dynamic>> completeOrderDelivery(int messageId) =>
      ChatService.completeOrderDelivery(messageId);
  static Future<bool> toggleTrustedCustomer(int enduserId) =>
      ChatService.toggleTrustedCustomer(enduserId);
  static Future<Map<String, dynamic>> companyPackOrder(int messageId) =>
      ChatService.companyPackOrder(messageId);
  static Future<Map<String, dynamic>> forfeitOrderCoins(int messageId) =>
      ChatService.forfeitOrderCoins(messageId);
  static Future<Map<String, dynamic>> rechargeEndUserWallet(
    int enduserId,
    int amount,
  ) => WalletService.recharge(
    role: UserRole.enduser,
    id: enduserId,
    amount: amount,
  );

  // ── Unified Wallet Helpers ──────────────────────────────────────────────────
  static Future<int> getCompanyCoinBalance({int? companyId}) async {
    if (companyId == null || companyId <= 0) return 1000;
    return WalletService.getBalance(role: UserRole.company, id: companyId);
  }

  static Future<Map<String, dynamic>> rechargeCompanyWallet(
    int companyId,
    int amount,
  ) => WalletService.recharge(
    role: UserRole.company,
    id: companyId,
    amount: amount,
  );

  static Future<int> deductCompanyCoins(int amount, {int? companyId}) async {
    if (companyId == null || companyId <= 0) return 1000;
    final res = await WalletService.deductCoins(
      role: UserRole.company,
      id: companyId,
      amount: amount,
      reason: 'Commitment extension fee',
    );
    return (res['coins_balance'] as num?)?.toInt() ?? 1000;
  }

  static Future<int> getSupplierCoinBalance(int supplierId) =>
      WalletService.getBalance(role: UserRole.supplier, id: supplierId);

  static Future<Map<String, dynamic>> rechargeSupplierWallet(
    int supplierId,
    int amount,
  ) => WalletService.recharge(
    role: UserRole.supplier,
    id: supplierId,
    amount: amount,
  );

  // ── Commitment Cost Calculator ──────────────────────────────────────────────
  static int calcExtensionCoinCost(
    int extensionDays,
    int extensionCount, {
    double? billAmount,
  }) => CommitmentService.calcExtensionCoinCost(
    extensionDays,
    extensionCount,
    billAmount: billAmount,
  );

  static int calcPremiumExtensionTokens({
    required double billAmount,
    required int existingExtensionCount,
  }) => CommitmentService.calcPremiumExtensionTokens(
    billAmount: billAmount,
    existingExtensionCount: existingExtensionCount,
  );
}
