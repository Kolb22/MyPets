use std::{collections::BTreeMap, sync::Arc};

use axum::{
    body::Bytes,
    extract::{
        rejection::{BytesRejection, JsonRejection, QueryRejection},
        FromRequestParts, Path, Query, State,
    },
    http::{header, request::Parts, HeaderMap, StatusCode},
    response::{IntoResponse, Response},
    Json,
};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use uuid::Uuid;

use super::{json_rejection, ApiError, AppState};
use crate::domain::{EmergencyContact, Pet, PetPatch, ProfileErrors};

pub(super) struct Owner(Uuid);

impl FromRequestParts<Arc<AppState>> for Owner {
    type Rejection = ApiError;

    async fn from_request_parts(
        parts: &mut Parts,
        state: &Arc<AppState>,
    ) -> Result<Self, Self::Rejection> {
        let token = parts
            .headers
            .get(header::AUTHORIZATION)
            .and_then(|value| value.to_str().ok())
            .and_then(bearer_token)
            .ok_or_else(ApiError::unauthenticated)?;
        state
            .pets
            .authenticate(token)
            .await?
            .map(Self)
            .ok_or_else(ApiError::unauthenticated)
    }
}

fn bearer_token(header: &str) -> Option<&str> {
    let mut parts = header.split_ascii_whitespace();
    let scheme = parts.next()?;
    let token = parts.next()?;
    (scheme.eq_ignore_ascii_case("Bearer") && parts.next().is_none()).then_some(token)
}

#[derive(Serialize)]
struct EmergencyContactResponse {
    name: String,
    phone: String,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct PetResponse {
    id: String,
    name: String,
    feeding_instructions: Option<String>,
    routines: Option<String>,
    medication_instructions: Option<String>,
    emergency_contact: Option<EmergencyContactResponse>,
}

impl From<Pet> for PetResponse {
    fn from(pet: Pet) -> Self {
        let profile = pet.profile;
        Self {
            id: pet.id.to_string(),
            name: profile.name,
            feeding_instructions: profile.feeding_instructions,
            routines: profile.routines,
            medication_instructions: profile.medication_instructions,
            emergency_contact: profile
                .emergency_contact
                .map(|contact| EmergencyContactResponse {
                    name: contact.name,
                    phone: contact.phone,
                }),
        }
    }
}

#[derive(Serialize)]
struct PetListResponse {
    items: Vec<PetResponse>,
}

pub(super) async fn create(
    State(state): State<Arc<AppState>>,
    Owner(owner_id): Owner,
    payload: Result<Json<BTreeMap<String, Value>>, JsonRejection>,
) -> Result<Response, ApiError> {
    let Json(fields) = payload.map_err(json_rejection)?;
    let draft = parse_profile(fields, true)?
        .into_draft()
        .map_err(profile_errors)?;
    let pet = state.pets.create(owner_id, draft).await?;
    let location = format!("/api/v1/pets/{}", pet.id);
    Ok((
        StatusCode::CREATED,
        [
            (header::LOCATION, location),
            (header::CACHE_CONTROL, String::from("no-store")),
        ],
        Json(PetResponse::from(pet)),
    )
        .into_response())
}

fn parse_profile(
    mut fields: BTreeMap<String, Value>,
    name_required: bool,
) -> Result<PetPatch, ApiError> {
    let mut errors = BTreeMap::new();
    let name = match fields.remove("name") {
        Some(Value::String(value)) => Some(value),
        Some(_) => {
            errors.insert(String::from("name"), "invalid_type");
            None
        }
        None if name_required => {
            errors.insert(String::from("name"), "required");
            None
        }
        None => None,
    };
    let feeding_instructions = read_optional_text(&mut fields, "feedingInstructions", &mut errors);
    let routines = read_optional_text(&mut fields, "routines", &mut errors);
    let medication_instructions =
        read_optional_text(&mut fields, "medicationInstructions", &mut errors);
    let emergency_contact = match fields.remove("emergencyContact") {
        Some(Value::Object(mut contact)) => {
            let name = read_contact_field(&mut contact, "name", &mut errors);
            let phone = read_contact_field(&mut contact, "phone", &mut errors);
            errors.extend(
                contact
                    .into_iter()
                    .map(|(key, _)| (format!("emergencyContact.{key}"), "unknown_field")),
            );
            name.zip(phone)
                .map(|(name, phone)| Some(EmergencyContact { name, phone }))
        }
        Some(Value::Null) => Some(None),
        Some(_) => {
            errors.insert(String::from("emergencyContact"), "invalid_type");
            None
        }
        None => None,
    };
    errors.extend(fields.into_keys().map(|field| (field, "unknown_field")));

    let validated = PetPatch {
        name,
        feeding_instructions,
        routines,
        medication_instructions,
        emergency_contact,
    }
    .validate();
    if let Err(fields) = &validated {
        errors.extend(fields.iter().map(|&(field, code)| (field.to_owned(), code)));
    }
    if !errors.is_empty() {
        return Err(ApiError::validation(errors));
    }
    validated.map_err(profile_errors)
}

fn read_contact_field(
    object: &mut serde_json::Map<String, Value>,
    field: &str,
    errors: &mut BTreeMap<String, &'static str>,
) -> Option<String> {
    let code = match object.remove(field) {
        Some(Value::String(value)) => return Some(value),
        Some(_) => "invalid_type",
        None => "required",
    };
    errors.insert(format!("emergencyContact.{field}"), code);
    None
}

fn read_optional_text(
    fields: &mut BTreeMap<String, Value>,
    field: &str,
    errors: &mut BTreeMap<String, &'static str>,
) -> Option<Option<String>> {
    match fields.remove(field) {
        Some(Value::String(value)) => Some(Some(value)),
        Some(Value::Null) => Some(None),
        Some(_) => {
            errors.insert(field.to_owned(), "invalid_type");
            None
        }
        None => None,
    }
}

fn profile_errors(errors: ProfileErrors) -> ApiError {
    ApiError::validation(
        errors
            .into_iter()
            .map(|(key, code)| (key.to_owned(), code))
            .collect(),
    )
}

pub(super) async fn update(
    State(state): State<Arc<AppState>>,
    Owner(owner_id): Owner,
    Path(id): Path<String>,
    payload: Result<Json<BTreeMap<String, Value>>, JsonRejection>,
) -> Result<Response, ApiError> {
    let id = parse_pet_id(&id)?;
    let Json(fields) = payload.map_err(json_rejection)?;
    let patch = parse_profile(fields, false)?;
    let pet = state
        .pets
        .update(owner_id, id, patch)
        .await?
        .ok_or_else(ApiError::pet_not_found)?;
    Ok((
        [(header::CACHE_CONTROL, "no-store")],
        Json(PetResponse::from(pet)),
    )
        .into_response())
}

pub(super) async fn list(
    State(state): State<Arc<AppState>>,
    Owner(owner_id): Owner,
) -> Result<Response, ApiError> {
    let items = state
        .pets
        .list(owner_id)
        .await?
        .into_iter()
        .map(PetResponse::from)
        .collect();
    Ok((
        [(header::CACHE_CONTROL, "no-store")],
        Json(PetListResponse { items }),
    )
        .into_response())
}

#[derive(Serialize)]
struct ShareResponse {
    url: String,
}

#[derive(Default, Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub(super) struct ShareOptions {
    include_emergency_contact: Option<bool>,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct SharePreviewResponse {
    name: String,
    feeding_instructions: Option<String>,
    routines: Option<String>,
    medication_instructions: Option<String>,
    emergency_contact: Option<EmergencyContactResponse>,
    can_include_emergency_contact: bool,
}

pub(super) async fn share_preview(
    State(state): State<Arc<AppState>>,
    Owner(owner_id): Owner,
    Path(id): Path<String>,
    query: Result<Query<ShareOptions>, QueryRejection>,
) -> Result<Response, ApiError> {
    let id = parse_pet_id(&id)?;
    let Query(options) = query.map_err(|_| {
        ApiError::new(
            StatusCode::BAD_REQUEST,
            "invalid_request",
            "Invalid preview query.",
        )
    })?;
    let preview = state
        .pets
        .share_preview(owner_id, id, options.include_emergency_contact)
        .await?
        .ok_or_else(ApiError::pet_not_found)?;
    let profile = preview.profile;
    Ok((
        [(header::CACHE_CONTROL, "no-store")],
        Json(SharePreviewResponse {
            name: profile.name,
            feeding_instructions: profile.feeding_instructions,
            routines: profile.routines,
            medication_instructions: profile.medication_instructions,
            emergency_contact: profile
                .emergency_contact
                .map(|contact| EmergencyContactResponse {
                    name: contact.name,
                    phone: contact.phone,
                }),
            can_include_emergency_contact: preview.can_include_emergency_contact,
        }),
    )
        .into_response())
}

fn share_options(headers: &HeaderMap, body: &[u8]) -> Result<ShareOptions, ApiError> {
    if body.is_empty() {
        return Ok(ShareOptions::default());
    }
    let content_type = headers
        .get(header::CONTENT_TYPE)
        .and_then(|value| value.to_str().ok())
        .and_then(|value| value.split(';').next());
    if !content_type.is_some_and(|value| value.trim().eq_ignore_ascii_case("application/json")) {
        return Err(ApiError::new(
            StatusCode::UNSUPPORTED_MEDIA_TYPE,
            "unsupported_media_type",
            "Send the request as application/json.",
        ));
    }
    Json::<ShareOptions>::from_bytes(body)
        .map(|Json(options)| options)
        .map_err(json_rejection)
}

pub(super) async fn share(
    State(state): State<Arc<AppState>>,
    Owner(owner_id): Owner,
    Path(id): Path<String>,
    headers: HeaderMap,
    body: Result<Bytes, BytesRejection>,
) -> Result<Response, ApiError> {
    let id = parse_pet_id(&id)?;
    let body = body.map_err(|error| {
        ApiError::new(error.status(), "invalid_request", "Invalid request body.")
    })?;
    let options = share_options(&headers, &body)?;
    let token = state
        .pets
        .share(owner_id, id, options.include_emergency_contact)
        .await?
        .ok_or_else(ApiError::pet_not_found)?;
    Ok((
        [(header::CACHE_CONTROL, "no-store")],
        Json(ShareResponse {
            url: format!("{}/s/{token}", state.public_origin),
        }),
    )
        .into_response())
}

pub(super) async fn revoke_share(
    State(state): State<Arc<AppState>>,
    Owner(owner_id): Owner,
    Path(id): Path<String>,
) -> Result<Response, ApiError> {
    let id = parse_pet_id(&id)?;
    if !state.pets.revoke_share(owner_id, id).await? {
        return Err(ApiError::pet_not_found());
    }
    Ok((
        StatusCode::NO_CONTENT,
        [(header::CACHE_CONTROL, "no-store")],
    )
        .into_response())
}

pub(super) async fn detail(
    State(state): State<Arc<AppState>>,
    Owner(owner_id): Owner,
    Path(id): Path<String>,
) -> Result<Response, ApiError> {
    let id = parse_pet_id(&id)?;
    let pet = state
        .pets
        .detail(owner_id, id)
        .await?
        .ok_or_else(ApiError::pet_not_found)?;
    Ok((
        [(header::CACHE_CONTROL, "no-store")],
        Json(PetResponse::from(pet)),
    )
        .into_response())
}

fn parse_pet_id(id: &str) -> Result<Uuid, ApiError> {
    Uuid::parse_str(id).map_err(|_| ApiError::invalid_id())
}
