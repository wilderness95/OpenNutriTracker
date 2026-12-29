package com.opennutritracker.ont.opennutritracker

import android.content.Context
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.StepsRecord
import androidx.health.connect.client.request.AggregateGroupByPeriodRequest
import androidx.health.connect.client.request.AggregateRequest
import androidx.health.connect.client.time.TimeRangeFilter
import java.time.Instant
import java.time.LocalDate
import java.time.Period

/**
 * Reads step totals from Health Connect.
 *
 * Always as aggregates, never as records: a phone and a watch both write the
 * same walk, and only the aggregate counts it once.
 */
object HealthConnectStepsReader {

    suspend fun hasPermission(context: Context): Boolean =
        HealthConnectClient.getOrCreate(context)
            .permissionController
            .getGrantedPermissions()
            .contains(HealthPermission.getReadPermission(StepsRecord::class))

    /**
     * Steps per local calendar day in `[from, toExclusive)`, keyed
     * `yyyy-MM-dd`. A day without any data is left out, not reported as 0.
     */
    suspend fun readDailySteps(
        context: Context,
        from: LocalDate,
        toExclusive: LocalDate,
    ): Map<String, Long> =
        HealthConnectClient.getOrCreate(context)
            .aggregateGroupByPeriod(
                AggregateGroupByPeriodRequest(
                    metrics = setOf(StepsRecord.COUNT_TOTAL),
                    timeRangeFilter = TimeRangeFilter.between(
                        from.atStartOfDay(),
                        toExclusive.atStartOfDay(),
                    ),
                    timeRangeSlicer = Period.ofDays(1),
                ),
            )
            .mapNotNull { day ->
                day.result[StepsRecord.COUNT_TOTAL]?.let {
                    day.startTime.toLocalDate().toString() to it
                }
            }
            .toMap()

    /** Steps between two instants, e.g. during a workout. */
    suspend fun readStepsBetween(
        context: Context,
        fromMillis: Long,
        toMillis: Long,
    ): Long =
        HealthConnectClient.getOrCreate(context)
            .aggregate(
                AggregateRequest(
                    metrics = setOf(StepsRecord.COUNT_TOTAL),
                    timeRangeFilter = TimeRangeFilter.between(
                        Instant.ofEpochMilli(fromMillis),
                        Instant.ofEpochMilli(toMillis),
                    ),
                ),
            )[StepsRecord.COUNT_TOTAL] ?: 0L
}
