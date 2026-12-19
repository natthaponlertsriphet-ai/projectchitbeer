class UserModel {
  final int id;
  final String empCode;
  final String nameTh;
  final String nameEn;
  final String role; // 'admin' | 'employee'
  final int departmentId;
  final String departmentName;
  final String position;
  final String email;
  final String phone;
  final String avatarUrl;

  const UserModel({
    required this.id,
    required this.empCode,
    required this.nameTh,
    required this.nameEn,
    required this.role,
    required this.departmentId,
    required this.departmentName,
    required this.position,
    required this.email,
    required this.phone,
    required this.avatarUrl,
  });

  bool get isAdmin => role == 'admin';

  factory UserModel.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final parsedId = rawId is num
        ? rawId.toInt()
        : int.tryParse(rawId?.toString() ?? '') ?? 0;

    final rawDeptId = json['departmentId'] ?? json['department_id'] ?? json['deptId'];
    final parsedDeptId = rawDeptId is num
        ? rawDeptId.toInt()
        : int.tryParse(rawDeptId?.toString() ?? '') ?? 1;

    final empCode = (json['empCode'] as String?) ??
        (json['emp_code'] as String?) ??
        (json['code'] as String?) ??
        (json['username'] as String?) ??
        '';
    final nameTh = (json['nameTh'] as String?) ??
        (json['name_th'] as String?) ??
        empCode;
    final nameEn = (json['nameEn'] as String?) ??
        (json['name_en'] as String?) ??
        empCode;

    return UserModel(
      id: parsedId,
      empCode: empCode,
      nameTh: nameTh,
      nameEn: nameEn,
      role: (json['role'] as String?) ?? 'employee',
      departmentId: parsedDeptId,
      departmentName: (json['departmentName'] as String?) ??
          (json['department_name'] as String?) ??
          'Chit Holding',
      position: (json['position'] as String?) ?? 'พนักงาน',
      email: (json['email'] as String?) ?? '',
      phone: (json['phone'] as String?) ?? '-',
      avatarUrl: (json['avatarUrl'] as String?) ??
          (json['avatar_url'] as String?) ??
          '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'empCode': empCode,
      'nameTh': nameTh,
      'nameEn': nameEn,
      'role': role,
      'departmentId': departmentId,
      'departmentName': departmentName,
      'position': position,
      'email': email,
      'phone': phone,
      'avatarUrl': avatarUrl,
    };
  }
}
