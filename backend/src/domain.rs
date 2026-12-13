use uuid::Uuid;

pub struct Account {
    pub id: Uuid,
    pub password_hash: String,
}

pub struct RegisteredOwner {
    pub id: Uuid,
    pub email: String,
}

pub struct Session {
    pub access_token: String,
    pub expires_in: i32,
}

pub struct EmergencyContact {
    pub name: String,
    pub phone: String,
}

pub struct Pet {
    pub id: Uuid,
    pub profile: PetDraft,
}

pub struct SharedPetProfile {
    pub name: String,
    pub feeding_instructions: Option<String>,
    pub routines: Option<String>,
    pub medication_instructions: Option<String>,
    pub emergency_contact: Option<EmergencyContact>,
}

pub struct SharePreview {
    pub profile: SharedPetProfile,
    pub can_include_emergency_contact: bool,
}

pub type ProfileErrors = Vec<(&'static str, &'static str)>;

pub struct PetDraft {
    pub name: String,
    pub feeding_instructions: Option<String>,
    pub routines: Option<String>,
    pub medication_instructions: Option<String>,
    pub emergency_contact: Option<EmergencyContact>,
}

pub struct PetPatch {
    pub name: Option<String>,
    pub feeding_instructions: Option<Option<String>>,
    pub routines: Option<Option<String>>,
    pub medication_instructions: Option<Option<String>>,
    pub emergency_contact: Option<Option<EmergencyContact>>,
}

impl PetPatch {
    pub fn validate(mut self) -> Result<Self, ProfileErrors> {
        let mut errors = Vec::new();
        if let Some(name) = self.name.as_mut() {
            validate_required(name, "name", 80, &mut errors);
        }
        validate_optional(
            &mut self.feeding_instructions,
            "feedingInstructions",
            &mut errors,
        );
        validate_optional(&mut self.routines, "routines", &mut errors);
        validate_optional(
            &mut self.medication_instructions,
            "medicationInstructions",
            &mut errors,
        );
        if let Some(Some(contact)) = self.emergency_contact.as_mut() {
            validate_required(&mut contact.name, "emergencyContact.name", 80, &mut errors);
            validate_required(
                &mut contact.phone,
                "emergencyContact.phone",
                40,
                &mut errors,
            );
        }

        if errors.is_empty() {
            Ok(self)
        } else {
            Err(errors)
        }
    }

    pub fn into_draft(self) -> Result<PetDraft, ProfileErrors> {
        let name = self.name.ok_or_else(|| vec![("name", "required")])?;
        Ok(PetDraft {
            name,
            feeding_instructions: self.feeding_instructions.flatten(),
            routines: self.routines.flatten(),
            medication_instructions: self.medication_instructions.flatten(),
            emergency_contact: self.emergency_contact.flatten(),
        })
    }
}

fn validate_required(
    value: &mut String,
    field: &'static str,
    limit: usize,
    errors: &mut ProfileErrors,
) {
    *value = value.trim().to_owned();
    if value.is_empty() {
        errors.push((field, "required"));
    } else {
        validate_text(value, field, limit, errors);
    }
}

fn validate_optional(
    value: &mut Option<Option<String>>,
    field: &'static str,
    errors: &mut ProfileErrors,
) {
    if let Some(Some(text)) = value {
        *text = text.trim().to_owned();
        if text.is_empty() {
            *value = Some(None);
        } else {
            validate_text(text, field, 1000, errors);
        }
    }
}

fn validate_text(text: &str, field: &'static str, limit: usize, errors: &mut ProfileErrors) {
    if text.contains('\0') {
        errors.push((field, "invalid_value"));
    } else if text.chars().count() > limit {
        errors.push((field, "too_long"));
    }
}
