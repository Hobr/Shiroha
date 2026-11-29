use beamlet_transport_nats::{Nats, Options};
use std::time::Duration;

/// 验证连接期限覆盖 TCP 已连接但服务端不发送 INFO 的场景.
#[tokio::test]
async fn configured_connection_timeout_covers_a_server_that_never_sends_info() {
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let address = listener.local_addr().unwrap().to_string();
    let connection = Nats::connect(
        &address,
        Options {
            connect_timeout: Duration::from_millis(30),
            subscription_capacity: 2,
        },
    );
    tokio::pin!(connection);
    let socket = tokio::select! {
        accepted = listener.accept() => accepted.unwrap().0,
        _ = &mut connection => panic!("connection ended before accepting TCP"),
    };
    let result = tokio::time::timeout(Duration::from_secs(1), connection)
        .await
        .expect("connection timeout ignored");
    assert!(result.is_err());
    drop(socket);
}
