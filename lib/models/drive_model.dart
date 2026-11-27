class DriveModel {
  final String id;
  final String company;
  final String role;
  final String ctcLpa;
  final String stage; // Applied, OA, Technical, HR, Offer
  final DateTime updatedAt;

  DriveModel({
    required this.id,
    required this.company,
    required this.role,
    required this.ctcLpa,
    required this.stage,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'company': company,
        'role': role,
        'ctcLpa': ctcLpa,
        'stage': stage,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory DriveModel.fromMap(Map<dynamic, dynamic> map) => DriveModel(
        id: map['id'] as String,
        company: map['company'] as String,
        role: map['role'] as String,
        ctcLpa: map['ctcLpa'] as String,
        stage: map['stage'] as String,
        updatedAt: DateTime.parse(map['updatedAt'] as String),
      );
}