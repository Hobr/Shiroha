// RoleSession 身份、固定能力集、SessionState 单调状态与 Announcement 本地租约模型.
module session {
  type SessionState =
    | StateAccepting
    | StateDraining
    | StateOffline

  type SessionEntry =
    | AbsentEntry
    | Entry({
        caps: int,
        sessionState: SessionState,
        lastSeenAt: int,
      })

  pure val CAPS = Set(1, 2)
  pure val MAX_NOW = 4
  pure val LEASE_TIMEOUT = 2

  pure def stateRank(s: SessionState): int =
    match s {
      | StateAccepting => 1
      | StateDraining => 2
      | StateOffline => 3
    }

  pure def isSessionRoutable(entry: SessionEntry, currentTime: int): bool =
    match entry {
      | AbsentEntry => false
      | Entry(e) => e.sessionState == StateAccepting and currentTime - e.lastSeenAt < LEASE_TIMEOUT
    }

  var entry: SessionEntry
  var initialCaps: int
  var now: int
  var maxStateRank: int
  var rejectedInvalid: bool

  action init: bool = all {
    entry' = AbsentEntry,
    initialCaps' = 0,
    now' = 0,
    maxStateRank' = 0,
    rejectedInvalid' = false,
  }

  // Announcement 观测规则:
  // 同会话内能力集固定不变, SessionState 仅按 Accepting -> Draining -> Offline 单调推进并刷新到达时间; 能力不一致或状态回退均被拒绝.
  action observeAnnouncement(caps: int, observedState: SessionState): bool = {
    val rank = stateRank(observedState)
    val accepted = match entry {
      | AbsentEntry => true
      | Entry(e) => caps == e.caps and rank >= stateRank(e.sessionState)
    }
    val nextEntry =
      if (accepted) Entry({ caps: caps, sessionState: observedState, lastSeenAt: now })
      else entry
    val nextInitialCaps = match entry {
      | AbsentEntry => caps
      | Entry(_) => initialCaps
    }
    val nextMaxRank =
      if (accepted and rank > maxStateRank) rank
      else maxStateRank
    all {
      entry' = nextEntry,
      initialCaps' = nextInitialCaps,
      maxStateRank' = nextMaxRank,
      rejectedInvalid' = (rejectedInvalid or not(accepted)),
      now' = now,
    }
  }

  action advanceClock: bool = all {
    now < MAX_NOW,
    now' = now + 1,
    entry' = entry,
    initialCaps' = initialCaps,
    maxStateRank' = maxStateRank,
    rejectedInvalid' = rejectedInvalid,
  }

  action step: bool = any {
    {
      nondet caps = CAPS.oneOf()
      nondet observedState = Set(StateAccepting, StateDraining, StateOffline).oneOf()
      observeAnnouncement(caps, observedState)
    },
    advanceClock,
  }

  // 仅当会话处于 StateAccepting 且距最近有效通告到达未超出本地租约期限时才可路由.
  val routableRequiresAcceptingAndFreshLease: bool =
    isSessionRoutable(entry, now) iff
      match entry {
        | AbsentEntry => false
        | Entry(e) => e.sessionState == StateAccepting and (now - e.lastSeenAt < LEASE_TIMEOUT)
      }

  // 会话能力集固定不变, SessionState 按 Accepting -> Draining -> Offline 单调推进, 到达时间不超过本地单调时钟.
  val sessionImmutableCapsAndMonotonicState: bool =
    match entry {
      | AbsentEntry => maxStateRank == 0 and initialCaps == 0
      | Entry(e) => e.caps == initialCaps and stateRank(e.sessionState) == maxStateRank and e.lastSeenAt <= now
    }

  // 非 Accepting 状态永不可路由.
  val nonAcceptingNeverRoutable: bool =
    match entry {
      | AbsentEntry => not(isSessionRoutable(entry, now))
      | Entry(e) => (e.sessionState != StateAccepting) implies not(isSessionRoutable(entry, now))
    }

  val invariants: bool = and {
    routableRequiresAcceptingAndFreshLease,
    sessionImmutableCapsAndMonotonicState,
    nonAcceptingNeverRoutable,
  }

  val witnessRoutable: bool =
    isSessionRoutable(entry, now)

  val witnessTtlExpires: bool =
    match entry {
      | AbsentEntry => false
      | Entry(e) => e.sessionState == StateAccepting and not(isSessionRoutable(entry, now))
    }

  val witnessDrainingStopsRouting: bool =
    match entry {
      | AbsentEntry => false
      | Entry(e) => e.sessionState == StateDraining and (now - e.lastSeenAt < LEASE_TIMEOUT) and not(isSessionRoutable(entry, now))
    }

  val witnessInvalidRejected: bool =
    rejectedInvalid
}
