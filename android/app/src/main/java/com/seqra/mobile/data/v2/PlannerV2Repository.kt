package com.seqra.mobile.data.v2

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/** Single entry point for 2.0 Android screens; UI must not mutate snapshots directly. */
class PlannerV2Repository(private val store: PlannerV2SnapshotStore) {
    private val _data = MutableStateFlow(PlannerV2Data())
    val data: StateFlow<PlannerV2Data> = _data.asStateFlow()
    suspend fun restore() { _data.value = store.load() }
    suspend fun replace(next: PlannerV2Data) { PlannerV2Validator.validate(next); store.save(next); _data.value = next }
}
