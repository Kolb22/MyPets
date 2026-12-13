mod auth;
mod pets;
mod shared_profile;

use std::{collections::BTreeMap, sync::Arc, time::Duration};

use axum::{
    extract::{rejection::JsonRejection, DefaultBodyLimit, Request, State},
    http::{header, HeaderValue, Method, StatusCode},
    middleware::{self, Next},
    response::{IntoResponse, Response},
    routing::{get, post},
    Json, Router,
};
use serde::{Deserialize, Serialize};
use sqlx::PgPool;
use tokio::{sync::Semaphore, time::timeout};
use url::{Host, Url};

use crate::application::{
    pets::OwnerPets,
    registration::{Register, RegisterError},
    shared_profiles::SharedProfiles,
    Login, LoginError,
};

pub struct AppState {
    pub login: Login,
    pub register: Register,
    pub pets: OwnerPets,
    pub shared_profiles: SharedProfiles,
    pub public_origin: String,
}

pub fn router(state: AppState, pool: PgPool, allow_loopback_web: bool, production: bool) -> Router {
    let auth_slots = Arc::new(Semaphore::new(12));
    let api = Router::new()
        .route(
            "/api/v1/auth/register",
            auth::limit(
                post(register_handler).layer(DefaultBodyLimit::max(8192)),
                auth_slots.clone(),
                production.then_some(30),
            ),
        )
        .route(
            "/api/v1/auth/login",
            auth::limit(
                post(login_handler).layer(DefaultBodyLimit::max(8192)),
                auth_slots,
                production.then_some(120),
            ),
        )
        .route(
            "/api/v1/pets",
            get(pets::list)
                .post(pets::create)
                .layer(DefaultBodyLimit::max(40000)),
        )
        .route(
            "/api/v1/pets/{id}",
            get(pets::detail)
                .patch(pets::update)
                .layer(DefaultBodyLimit::max(40000)),
        )
        .route(
            "/api/v1/pets/{id}/share",
            post(pets::share)
                .delete(pets::revoke_share)
                .layer(DefaultBodyLimit::max(1024)),
        )
        .route("/api/v1/pets/{id}/share/preview", get(pets::share_preview));
    let api = if allow_loopback_web {
        api.layer(middleware::from_fn(loopback_cors))
    } else {
        api
    };
    let app = api
        .layer(middleware::from_fn(request_deadline))
        .route("/s/{token}", get(shared_profile::show))
        .with_state(Arc::new(state))
        .route(
            "/health/live",
            get(|| async { health(StatusCode::NO_CONTENT) }),
        )
        .route("/health/ready", get(move || ready(pool)));
    if production {
        app
    } else {
        app.merge(
            utoipa_swagger_ui::SwaggerUi::new("/docs").external_url_unchecked(
                "/openapi.json",
                serde_json::from_str(include_str!("../openapi.json"))
                    .expect("valid embedded OpenAPI JSON"),
            ),
        )
    }
}

fn health(status: StatusCode) -> impl IntoResponse {
    (status, [(header::CACHE_CONTROL, "no-store")])
}

async fn ready(pool: PgPool) -> impl IntoResponse {
    let status = match timeout(
        Duration::from_secs(1),
        sqlx::query("SELECT 1").execute(&pool),
    )
    .await
    {
        Ok(Ok(_)) => StatusCode::NO_CONTENT,
        _ => StatusCode::SERVICE_UNAVAILABLE,
    };
    health(status)
}

async fn request_deadline(request: Request, next: Next) -> Response {
    match timeout(Duration::from_secs(10), next.run(request)).await {
        Ok(response) => response,
        Err(_) => ApiError::new(
            StatusCode::SERVICE_UNAVAILABLE,
            "request_timeout",
            "The server could not complete the request in time.",
        )
        .into_response(),
    }
}

async fn loopback_cors(request: Request, next: Next) -> Response {
    let origin = request
        .headers()
        .get(header::ORIGIN)
        .filter(|value| {
            let Ok(origin) = value.to_str() else {
                return false;
            };
            let Ok(url) = Url::parse(origin) else {
                return false;
            };
            url.scheme() == "http"
                && url.origin().ascii_serialization() == origin
                && match url.host() {
                    Some(Host::Domain("localhost")) => true,
                    Some(Host::Ipv4(ip)) => ip.is_loopback(),
                    Some(Host::Ipv6(ip)) => ip.is_loopback(),
                    _ => false,
                }
        })
        .cloned();
    let preflight = request.method() == Method::OPTIONS
        && request
            .headers()
            .contains_key(header::ACCESS_CONTROL_REQUEST_METHOD);
    let mut response = if preflight && origin.is_some() {
        (
            StatusCode::NO_CONTENT,
            [
                (
                    header::ACCESS_CONTROL_ALLOW_METHODS,
                    "GET, POST, PATCH, DELETE",
                ),
                (
                    header::ACCESS_CONTROL_ALLOW_HEADERS,
                    "authorization, content-type",
                ),
            ],
        )
            .into_response()
    } else {
        next.run(request).await
    };
    let headers = response.headers_mut();
    headers.append(header::VARY, HeaderValue::from_static("Origin"));
    if let Some(origin) = origin {
        headers.insert(header::ACCESS_CONTROL_ALLOW_ORIGIN, origin);
    }
    response
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct CredentialsRequest {
    email: String,
    password: String,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct LoginResponse {
    access_token: String,
    expires_in: i32,
}

#[derive(Serialize)]
struct RegisterResponse {
    id: String,
    email: String,
}

async fn register_handler(
    State(state): State<Arc<AppState>>,
    payload: Result<Json<CredentialsRequest>, JsonRejection>,
) -> Result<Response, ApiError> {
    let Json(request) = payload.map_err(json_rejection)?;
    let owner = state
        .register
        .execute(&request.email, request.password)
        .await
        .map_err(|error| match error {
            RegisterError::InvalidFields(fields) => {
                let mut response = ApiError::new(
                    StatusCode::UNPROCESSABLE_ENTITY,
                    "validation_failed",
                    "Check the registration fields.",
                );
                response.body.fields = fields
                    .into_iter()
                    .map(|(field, code)| (field.to_owned(), code))
                    .collect();
                response
            }
            RegisterError::EmailInUse => ApiError::new(
                StatusCode::CONFLICT,
                "email_in_use",
                "This email already has an account.",
            ),
            RegisterError::Internal(error) => error.into(),
        })?;
    Ok((
        StatusCode::CREATED,
        [(header::CACHE_CONTROL, "no-store")],
        Json(RegisterResponse {
            id: owner.id.to_string(),
            email: owner.email,
        }),
    )
        .into_response())
}

async fn login_handler(
    State(state): State<Arc<AppState>>,
    payload: Result<Json<CredentialsRequest>, JsonRejection>,
) -> Result<Response, ApiError> {
    let Json(request) = payload.map_err(json_rejection)?;
    let email = request.email.trim();
    if email.is_empty()
        || email.len() > 254
        || request.password.is_empty()
        || request.password.len() > 1024
    {
        return Err(ApiError::new(
            StatusCode::UNPROCESSABLE_ENTITY,
            "validation_failed",
            "Check the login fields.",
        ));
    }

    let session =
        state
            .login
            .execute(email, request.password)
            .await
            .map_err(|error| match error {
                LoginError::InvalidCredentials => ApiError::new(
                    StatusCode::UNAUTHORIZED,
                    "unauthenticated",
                    "Invalid email or password.",
                ),
                LoginError::Internal(error) => error.into(),
            })?;
    Ok((
        [(header::CACHE_CONTROL, "no-store")],
        Json(LoginResponse {
            access_token: session.access_token,
            expires_in: session.expires_in,
        }),
    )
        .into_response())
}

fn json_rejection(rejection: JsonRejection) -> ApiError {
    let status = rejection.status();
    let (code, message) = match status {
        StatusCode::UNSUPPORTED_MEDIA_TYPE => (
            "unsupported_media_type",
            "Send the request as application/json.",
        ),
        StatusCode::UNPROCESSABLE_ENTITY => ("validation_failed", "Check the request fields."),
        _ => ("invalid_request", "Invalid request body."),
    };
    ApiError::new(status, code, message)
}

struct ApiError {
    status: StatusCode,
    body: ErrorBody,
}

#[derive(Serialize)]
struct ErrorResponse {
    error: ErrorBody,
}

#[derive(Serialize)]
struct ErrorBody {
    code: &'static str,
    message: &'static str,
    #[serde(skip_serializing_if = "BTreeMap::is_empty")]
    fields: BTreeMap<String, &'static str>,
}

impl ApiError {
    fn new(status: StatusCode, code: &'static str, message: &'static str) -> Self {
        Self {
            status,
            body: ErrorBody {
                code,
                message,
                fields: BTreeMap::new(),
            },
        }
    }

    fn validation(fields: BTreeMap<String, &'static str>) -> Self {
        let mut error = Self::new(
            StatusCode::UNPROCESSABLE_ENTITY,
            "validation_failed",
            "Check the pet fields.",
        );
        error.body.fields = fields;
        error
    }

    fn unauthenticated() -> Self {
        Self::new(
            StatusCode::UNAUTHORIZED,
            "unauthenticated",
            "A valid access token is required.",
        )
    }

    fn invalid_id() -> Self {
        Self::new(
            StatusCode::BAD_REQUEST,
            "invalid_request",
            "Invalid pet ID.",
        )
    }

    fn pet_not_found() -> Self {
        Self::new(StatusCode::NOT_FOUND, "pet_not_found", "Pet not found.")
    }
}

impl From<anyhow::Error> for ApiError {
    fn from(_error: anyhow::Error) -> Self {
        eprintln!("API request failed");
        Self::new(
            StatusCode::INTERNAL_SERVER_ERROR,
            "internal_error",
            "The server could not complete the request.",
        )
    }
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        (
            self.status,
            [(header::CACHE_CONTROL, "no-store")],
            Json(ErrorResponse { error: self.body }),
        )
            .into_response()
    }
}
