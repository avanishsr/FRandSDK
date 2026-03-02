class ApiConfig {
  // Base URL for API endpoints
  //static const String baseUrl ='https://backendrender-v0a9.onrender.com';
  // static const String baseUrl = 'https://caryn-nasial-valeria.ngrok-free.dev';

  
  // Socket.IO runs on port 4000 (local socket.io server for frontend)
  // static const String socketBaseUrl = 'https://unheartily-porpoiselike-trudi.ngrok-free.dev';
 //static const String baseUrl = 'https://puckery-prerighteously-marley.ngrok-free.dev';

  static const String socketBaseUrl = 'http://117.203.243.201:4001';
  static const String baseUrl = 'http://117.203.243.201:5000';

  static const String socketBaseUrl2 = 'http://117.203.243.116:4001';
  static const String baseUrl2 = 'http://117.203.243.116:5000';

  // Mutable active server configuration (defaults to primary server)
  static String _currentBaseUrl = baseUrl;
  static String _currentSocketBaseUrl = socketBaseUrl;

  static String get currentBaseUrl => _currentBaseUrl;
  static String get currentSocketBaseUrl => _currentSocketBaseUrl;

  /// Switch to primary server (station 1)
  static void usePrimaryServer() {
    _currentBaseUrl = baseUrl;
    _currentSocketBaseUrl = socketBaseUrl;
  }

  /// Switch to secondary server (station 2)
  static void useSecondaryServer() {
    _currentBaseUrl = baseUrl2;
    _currentSocketBaseUrl = socketBaseUrl2;
  }

  
  // static const String socketBaseUrl = 'http://172.24.3.198:4001';
  // static const String baseUrl = 'http://172.24.3.198:5000';

  // FRS Configuration
  // TODO: Update these values from your environment or backend config
  static const String frsBaseUrl = 'https://192.168.1.173/bt/api'; // Update with your FRS base URL
  static Map<String, dynamic> get frsLoginCredentials => {
    'username': 'Administrator', // Update with your FRS username
    'password': r'pa$$word!', // Update with your FRS password (use raw string for special chars)
  };
  
  // API endpoint paths  
  static const String apiAuth = '/api/auth';  
  static const String apiUsers = '/api/users';
  static const String apiEmployee = '/api/employee';
  static const String apiVisitors = '/api/visitors';
  static const String apiVehicle = '/api/vehicle';
  static const String apiContract = '/api/contract';
  static const String apiPurchaseOrders = '/api/purchase-orders';
  static const String apiContractLabour = '/api/contract-labour';
  static const String apiAttendance = '/api/attendance';
  static const String apiMobileAttendance = '/api/mobile/attendance';
  static const String apiReports = '/api/reports';
  static const String apiDepartment = '/api/department';
  static const String apiDesignation = '/api/designation';
  static const String apiLocation = '/api/location';
  static const String apiRoles = '/api';
  static const String apiAadhaar = '/api';
  static const String apiLogs = '/api/logs';
  static const String apiDashboard = '/api/dashboard';
  
  // Full API URLs (built from currently active base URL)
  static String get authBaseUrl => '$_currentBaseUrl$apiAuth';
  static String get usersBaseUrl => '$_currentBaseUrl$apiUsers';
  static String get employeeBaseUrl => '$_currentBaseUrl$apiEmployee';
  static String get visitorsBaseUrl => '$_currentBaseUrl$apiVisitors';
  static String get vehicleBaseUrl => '$_currentBaseUrl$apiVehicle';
  static String get contractBaseUrl => '$_currentBaseUrl$apiContract';
  static String get purchaseOrdersBaseUrl => '$_currentBaseUrl$apiPurchaseOrders';
  static String get contractLabourBaseUrl => '$_currentBaseUrl$apiContractLabour';
  static String get attendanceBaseUrl => '$_currentBaseUrl$apiAttendance';
  static String get mobileAttendanceBaseUrl => '$_currentBaseUrl$apiMobileAttendance';
  static String get reportsBaseUrl => '$_currentBaseUrl$apiReports';
  static String get departmentBaseUrl => '$_currentBaseUrl$apiDepartment';
  static String get designationBaseUrl => '$_currentBaseUrl$apiDesignation';
  static String get locationBaseUrl => '$_currentBaseUrl$apiLocation';
  static String get rolesBaseUrl => '$_currentBaseUrl$apiRoles';
  static String get aadhaarBaseUrl => '$_currentBaseUrl$apiAadhaar';
  static String get logsBaseUrl => '$_currentBaseUrl$apiLogs';
  static String get dashboardBaseUrl => '$_currentBaseUrl$apiDashboard';
  
  // Auth endpoints
  static String authLogin() => '$authBaseUrl/login';
  static String authVerifyOtp() => '$authBaseUrl/verify-otp';
  static String authUserLogin() => '$authBaseUrl/user/login';
  
  // Users endpoints
  static String usersCreate() => '$usersBaseUrl/create';
  static String usersList() => '$usersBaseUrl/list';
  static String usersDetails(String id) => '$usersBaseUrl/$id';
  static String usersUpdate(String id) => '$usersBaseUrl/update/$id';
  static String usersDelete(String id) => '$usersBaseUrl/delete/$id';
  
  // Employee endpoints
  static String employeeList(String role) =>
      '$employeeBaseUrl/list/${Uri.encodeComponent(role)}';
  static String employeeDetails(String id) => '$employeeBaseUrl/$id';
  static String employeeCreate({String? fetch}) {
    if (fetch != null) return '$employeeBaseUrl/create?fetch=$fetch';
    return '$employeeBaseUrl/create';
  }
  static String employeeUpdate(String id) => '$employeeBaseUrl/update/$id';
  static String employeeDelete(String id) => '$employeeBaseUrl/delete/$id';
  static String employeeBulkInsert() => '$employeeBaseUrl/bulk-insert';
  static String employeeTemplateDownload() => '$employeeBaseUrl/template/download-excel';
  static String employeeProfile(String id) => '$employeeBaseUrl/profile/$id';
  static String employeeProfileUpdate(String id) => '$employeeBaseUrl/profile/update/$id';
  static String employeeUpdateStatus() => '$employeeBaseUrl/update-status';
  static String employeeUpdateActiveStatus() => '$employeeBaseUrl/update-active-status';
  static String employeeGenerateIdCard(String employeeId) => '$_currentBaseUrl/api/pass-download/generateEmployeeIdCard/${Uri.encodeComponent(employeeId)}';
  
  // Visitors endpoints
  static String visitorsCreate() => '$visitorsBaseUrl/create';
  static String visitorsList({required String role, String status = 'active'}) =>
      '$visitorsBaseUrl/list/${Uri.encodeComponent(role)}/${Uri.encodeComponent(status)}';
  static String visitorsDetails(String id) => '$visitorsBaseUrl/$id';
  static String visitorsUpdate(String id) => '$visitorsBaseUrl/update/$id';
  static String visitorsUpdateStatus() => '$visitorsBaseUrl/update-status';
  static String visitorsCreateAppointment(String appointmentId) =>
      '$visitorsBaseUrl/createAppointment/$appointmentId';
  static String visitorsDelete(String id) => '$visitorsBaseUrl/delete/$id';
  static String visitorsGeneratePass(String visitorId) => '$visitorsBaseUrl/generateVisitorPass/${Uri.encodeComponent(visitorId)}';
  static String visitorsGeneratePassV2(String visitorId) => '$_currentBaseUrl/api/pass-download/generatevisitorPassV2/${Uri.encodeComponent(visitorId)}';
  
  // Vehicle endpoints
  static String vehicleCreate() => '$vehicleBaseUrl/create';
  static String vehicleFetchRc() => '$vehicleBaseUrl/fetch-rc';
  static String vehicleFetchDl(String role) => '$vehicleBaseUrl/fetch-dl/${Uri.encodeComponent(role)}';
  static String vehicleList(String role) =>
      '$vehicleBaseUrl/list/${Uri.encodeComponent(role)}';
  static String vehicleDetails(String id) => '$vehicleBaseUrl/$id';
  static String vehicleUpdate(String id) => '$vehicleBaseUrl/update/$id';
  static String vehicleDelete(String id) => '$vehicleBaseUrl/delete/$id';
  static String vehicleUpdateStatus() => '$vehicleBaseUrl/update-status';
  static String vehicleUpdateActiveStatus() => '$vehicleBaseUrl/update-active-status';
  static String vehicleGeneratePass(String vehicleId) => '$_currentBaseUrl/api/pass-download/generateVehiclePassV2/${Uri.encodeComponent(vehicleId)}';
  
  // Contract endpoints
  static String contractCreate() => '$contractBaseUrl/create';
  static String contractList() => '$contractBaseUrl/list';
  static String contractDetails(String id) => '$contractBaseUrl/$id';
  static String contractUpdate(String id) => '$contractBaseUrl/update/$id';
  static String contractDelete(String id) => '$contractBaseUrl/delete/$id';
  static String contractByGst(String gstNumber) => '$contractBaseUrl/gst/$gstNumber';
  
  // Purchase Orders endpoints
  static String purchaseOrdersCreate({String? fetch}) {
    if (fetch != null) return '$purchaseOrdersBaseUrl/create?fetch=$fetch';
    return '$purchaseOrdersBaseUrl/create';
  }
  static String purchaseOrdersList() => '$purchaseOrdersBaseUrl/list';
  static String purchaseOrdersDetails(String id) => '$purchaseOrdersBaseUrl/$id';
  static String purchaseOrdersUpdate(String id) => '$purchaseOrdersBaseUrl/update/$id';
  static String purchaseOrdersDelete(String id) => '$purchaseOrdersBaseUrl/delete/$id';
  
  // Contract Labour endpoints
  static String contractLabourCreate() => '$contractLabourBaseUrl/create';
  static String contractLabourList() => '$contractLabourBaseUrl/list';
  static String contractLabourDetails(String id) => '$contractLabourBaseUrl/$id';
  static String contractLabourUpdate(String id) => '$contractLabourBaseUrl/update/$id';
  static String contractLabourDelete(String id) => '$contractLabourBaseUrl/delete/$id';
  static String contractLabourBulkInsert() => '$contractLabourBaseUrl/bulk-insert';
  static String contractLabourTemplateDownload() => '$contractLabourBaseUrl/template/download-excel';
  static String contractLabourUpdateStatus() => '$contractLabourBaseUrl/update-status';
  static String contractLabourUpdateActiveStatus() => '$contractLabourBaseUrl/update-active-status';
  
  // Attendance endpoints
  static String attendanceList({String? date}) {
    if (date != null) return '$attendanceBaseUrl/list?date=$date';
    return '$attendanceBaseUrl/list';
  }
  static String attendanceReports() => '$attendanceBaseUrl/reports';
  static String attendanceReportsDetails(String attendanceId) => '$attendanceBaseUrl/reports/$attendanceId';
  static String attendanceDownload() => '$attendanceBaseUrl/download';
  static String attendanceVisitorList() => '$attendanceBaseUrl/list/visitor';
  static String attendanceVisitorDepartments() => '$attendanceBaseUrl/visitor/departments';
  static String attendanceVisitorTypes() => '$attendanceBaseUrl/visitor/visitor-types';
  static String attendanceVisitorDetails(String attendanceId) => '$attendanceBaseUrl/visitor/$attendanceId';
  static String attendanceVisitorsByDepartment() => '$attendanceBaseUrl/visitors';
  static String attendanceVisitorReport() => '$attendanceBaseUrl/visitor/report';
  static String attendanceContractLabourList() => '$attendanceBaseUrl/list/contractlabour';
  // Mobile attendance endpoints
  static String mobileAttendanceList({String? date, String? startDate, String? endDate}) {
    final params = <String>[];
    if (date != null) params.add('date=$date');
    if (startDate != null) params.add('startDate=$startDate');
    if (endDate != null) params.add('endDate=$endDate');
    final query = params.isNotEmpty ? '?${params.join('&')}' : '';
    return '$mobileAttendanceBaseUrl/list$query';
  }
  static String attendanceContractLabourDepartments() => '$attendanceBaseUrl/contractlabour/departments';
  static String attendanceContractLabourContractors() => '$attendanceBaseUrl/contractlabour/contractors';
  static String attendanceContractLabourReport() => '$attendanceBaseUrl/list/contractlabour/report';

  // Reports endpoints
  static String employeeAttendanceForMobileApp() => '$reportsBaseUrl/getEmployeeSpecificAttendanceForMobileApp';
  
  // Department endpoints
  static String departmentCreate() => '$departmentBaseUrl/create';
  static String departmentList() => '$departmentBaseUrl/list';
  static String departmentDetails(String id) => '$departmentBaseUrl/$id';
  static String departmentUpdate(String id) => '$departmentBaseUrl/update/$id';
  static String departmentDelete(String id) => '$departmentBaseUrl/delete/$id';
  
  // Designation endpoints
  static String designationCreate() => '$designationBaseUrl/create';
  static String designationList() => '$designationBaseUrl/list';
  static String designationDetails(String id) => '$designationBaseUrl/$id';
  static String designationUpdate(String id) => '$designationBaseUrl/update/$id';
  static String designationDelete(String id) => '$designationBaseUrl/delete/$id';
  
  // Location endpoints
  static String locationCreate() => '$locationBaseUrl/create';
  static String locationList() => '$locationBaseUrl/list';
  static String locationDetails(String id) => '$locationBaseUrl/$id';
  static String locationUpdate(String id) => '$locationBaseUrl/update/$id';
  static String locationDelete(String id) => '$locationBaseUrl/delete/$id';
  
  // Roles & Permissions endpoints
  static String permissionsCreate() => '$rolesBaseUrl/permissions/create';
  static String permissionsList() => '$rolesBaseUrl/permissions/list';
  static String permissionsDetails(String id) => '$rolesBaseUrl/permissions/$id';
  static String permissionsUpdate(String id) => '$rolesBaseUrl/permissions/update/$id';
  static String permissionsDelete(String id) => '$rolesBaseUrl/permissions/delete/$id';
  static String rolesCreate() => '$rolesBaseUrl/roles/create';
  static String rolesList() => '$rolesBaseUrl/roles/list';
  static String rolesDetails(String id) => '$rolesBaseUrl/roles/$id';
  static String rolesUpdate(String id) => '$rolesBaseUrl/roles/update/$id';
  static String rolesDelete(String id) => '$rolesBaseUrl/roles/delete/$id';
  static String changePassword() => '$rolesBaseUrl/employees/change-password';
  
  // Aadhaar endpoints
  static String verifyAadhaar() => '$aadhaarBaseUrl/verify-aadhaar';
  static String verifyAadhaarOtp() => '$aadhaarBaseUrl/verify-otp';
  static String uploadSelfie() => '$aadhaarBaseUrl/upload-selfie';
  static String uploadEmployeeSelfies() => '$aadhaarBaseUrl/employeeupload-selfies';
  static String fetchAttendanceRecord() => '$aadhaarBaseUrl/fetch_attendance_record';
  static String markManualAttendance() => '$aadhaarBaseUrl/mark_manual_attendance';
  
  // Logs endpoints
  static String logsList() => '$logsBaseUrl/';
  
  // Dashboard endpoints
  static String dashboardCounts() => '$dashboardBaseUrl/counts';
  static String dashboardVisitorStats() => '$dashboardBaseUrl/visitors/stats';
  static String dashboardEmployeeStats() => '$dashboardBaseUrl/employee/stats';
  static String dashboardLabourStats() => '$dashboardBaseUrl/labour/stats';
  static String dashboardEmployee() => '$dashboardBaseUrl/employee';
}
