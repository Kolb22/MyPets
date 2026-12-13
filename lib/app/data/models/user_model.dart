class User {
  int? id;
  String? firstName;
  String? lastName;
  String? email;
  String? code;
  String? createdDate;
  String? updatedDate;
  List<Null>? pet;

  User({
    this.id,
    this.firstName,
    this.lastName,
    this.email,
    this.code,
    this.createdDate,
    this.updatedDate,
    this.pet,
  });

  User.fromJson(Map<String, dynamic> json) {
    id = json['id'];
    firstName = json['firstName'];
    lastName = json['lastName'];
    email = json['email'];
    code = json['code'];
    createdDate = json['createdDate'];
    updatedDate = json['updatedDate'];
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = <String, dynamic>{};
    data['id'] = id;
    data['firstName'] = firstName;
    data['lastName'] = lastName;
    data['email'] = email;
    data['code'] = code;
    data['createdDate'] = createdDate;
    data['updatedDate'] = updatedDate;
    return data;
  }
}
