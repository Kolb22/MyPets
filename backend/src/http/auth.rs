use std::{
    sync::{Arc, Mutex},
    time::{Duration, Instant},
};

use axum::{
    extract::{Request, State},
    http::{header, HeaderValue, StatusCode},
    middleware::{self, Next},
    response::{IntoResponse, Response},
    routing::MethodRouter,
};
use tokio::sync::Semaphore;

use super::{ApiError, AppState};

const WINDOW: Duration = Duration::from_secs(60);

struct Quota {
    maximum: u32,
    used: u32,
    started: Instant,
}

impl Quota {
    fn take(&mut self, now: Instant) -> Result<(), u64> {
        let elapsed = now.duration_since(self.started);
        if elapsed >= WINDOW {
            self.started = now;
            self.used = 0;
        }
        if self.used == self.maximum {
            let remaining = WINDOW - elapsed;
            return Err(remaining.as_millis().div_ceil(1000).max(1) as u64);
        }
        self.used += 1;
        Ok(())
    }
}

struct AuthLimit {
    in_flight: Arc<Semaphore>,
    quota: Option<Mutex<Quota>>,
}

pub(super) fn limit(
    route: MethodRouter<Arc<AppState>>,
    in_flight: Arc<Semaphore>,
    maximum: Option<u32>,
) -> MethodRouter<Arc<AppState>> {
    let state = Arc::new(AuthLimit {
        in_flight,
        quota: maximum.map(|maximum| {
            Mutex::new(Quota {
                maximum,
                used: 0,
                started: Instant::now(),
            })
        }),
    });
    route.layer(middleware::from_fn_with_state(state, check_limit))
}

async fn check_limit(
    State(state): State<Arc<AuthLimit>>,
    request: Request,
    next: Next,
) -> Response {
    // A shared budget protects the origin without deriving identity from proxy headers.
    let Ok(_permit) = state.in_flight.try_acquire() else {
        return throttled(1);
    };
    if let Some(quota) = &state.quota {
        let admission = quota.lock().expect("auth quota lock").take(Instant::now());
        if let Err(retry_after) = admission {
            return throttled(retry_after);
        }
    }
    next.run(request).await
}

fn throttled(retry_after: u64) -> Response {
    let mut response = ApiError::new(
        StatusCode::TOO_MANY_REQUESTS,
        "rate_limited",
        "Too many authentication requests. Try again later.",
    )
    .into_response();
    response
        .headers_mut()
        .insert(header::RETRY_AFTER, HeaderValue::from(retry_after));
    response
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn quota_reopens_after_its_window() {
        let started = Instant::now();
        let mut quota = Quota {
            maximum: 2,
            used: 0,
            started,
        };
        assert_eq!(quota.take(started), Ok(()));
        assert_eq!(quota.take(started), Ok(()));
        assert_eq!(quota.take(started), Err(60));
        assert_eq!(quota.take(started + Duration::from_millis(59_900)), Err(1));
        assert_eq!(quota.take(started + WINDOW), Ok(()));
    }
}
