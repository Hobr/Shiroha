// RoleSession 固定能力集、SessionState 单调推进与 Announcement 本地租约场景测试.
module session_test {
  import session.* from "./session"

  // 持续收到同能力集 Accepting 通告续期本地租约, 未刷新则 TTL 到期退出可路由.
  run announcementRenewsLeaseAndExpiresWithoutRefreshTest =
    init
      .then(observeAnnouncement(1, StateAccepting))
      .expect(isSessionRoutable(entry, now))
      .then(advanceClock)
      .then(observeAnnouncement(1, StateAccepting))
      .then(advanceClock)
      .expect(isSessionRoutable(entry, now))
      .then(advanceClock)
      .expect(not(isSessionRoutable(entry, now)))

  // 能力集合篡改与状态回退均被拒绝, Draining 与 Offline 立即停止可路由.
  run rejectCapMutationAndStateRegressionTest =
    init
      .then(observeAnnouncement(1, StateAccepting))
      .then(observeAnnouncement(2, StateAccepting))
      .expect(and {
        rejectedInvalid,
        isSessionRoutable(entry, now),
        entry == Entry({ caps: 1, sessionState: StateAccepting, lastSeenAt: 0 }),
      })
      .then(observeAnnouncement(1, StateDraining))
      .expect(not(isSessionRoutable(entry, now)))
      .then(observeAnnouncement(1, StateAccepting))
      .expect(and {
        not(isSessionRoutable(entry, now)),
        entry == Entry({ caps: 1, sessionState: StateDraining, lastSeenAt: 0 }),
      })
      .then(observeAnnouncement(1, StateOffline))
      .then(observeAnnouncement(1, StateDraining))
      .expect(entry == Entry({ caps: 1, sessionState: StateOffline, lastSeenAt: 0 }))

  // 直接收到 Offline 通告亦不可路由, 也不允许再回退为 Accepting.
  run directOfflineSessionNeverRoutableTest =
    init
      .then(observeAnnouncement(1, StateOffline))
      .expect(not(isSessionRoutable(entry, now)))
      .then(observeAnnouncement(1, StateAccepting))
      .expect(and {
        rejectedInvalid,
        not(isSessionRoutable(entry, now)),
        entry == Entry({ caps: 1, sessionState: StateOffline, lastSeenAt: 0 }),
      })
}
