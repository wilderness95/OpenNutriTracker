package com.opennutritracker.ont.opennutritracker

import android.content.Context
import android.content.pm.PackageManager
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.StepsRecord
import androidx.health.connect.client.records.metadata.DataOrigin
import androidx.health.connect.client.request.AggregateGroupByPeriodRequest
import androidx.health.connect.client.request.AggregateRequest
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.time.TimeRangeFilter
import java.time.Instant
import java.time.LocalDate
import java.time.Period

/**
 * Reads step totals from Health Connect.
 *
 * Always as aggregates, never by adding up records: a phone and a watch both
 * write the same walk, and only the aggregate counts it once.
 *
 * That merging goes by time, so it fails for an app that writes one record for
 * the whole day, as OHealth is reported to: whatever the phone counted then
 * replaces only its own minutes of that record and the rest is added on top.
 * Hence the optional `source`, the package name of the one app to count.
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
        source: String?,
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
                    dataOriginFilter = originsOf(source),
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
        source: String?,
    ): Long =
        HealthConnectClient.getOrCreate(context)
            .aggregate(
                AggregateRequest(
                    metrics = setOf(StepsRecord.COUNT_TOTAL),
                    timeRangeFilter = TimeRangeFilter.between(
                        Instant.ofEpochMilli(fromMillis),
                        Instant.ofEpochMilli(toMillis),
                    ),
                    dataOriginFilter = originsOf(source),
                ),
            )[StepsRecord.COUNT_TOTAL] ?: 0L

    /**
     * The apps that recorded steps in the week up to and including [today],
     * each with its own total for today.
     */
    suspend fun readSources(context: Context, today: LocalDate): List<Map<String, Any?>> {
        val client = HealthConnectClient.getOrCreate(context)
        val tomorrow = today.plusDays(1)
        val packages = sortedSetOf<String>()
        var pageToken: String? = null
        do {
            val response = client.readRecords(
                ReadRecordsRequest(
                    recordType = StepsRecord::class,
                    timeRangeFilter = TimeRangeFilter.between(
                        today.minusDays(6).atStartOfDay(),
                        tomorrow.atStartOfDay(),
                    ),
                    pageSize = 5000,
                    pageToken = pageToken,
                ),
            )
            response.records.mapTo(packages) { it.metadata.dataOrigin.packageName }
            pageToken = response.pageToken
        } while (!pageToken.isNullOrEmpty())
        return packages.map {
            mapOf(
                "packageName" to it,
                "label" to appLabel(context, it),
                "stepsToday" to
                    (readDailySteps(context, today, tomorrow, it)[today.toString()] ?: 0L),
            )
        }
    }

    /**
     * The app's name as the launcher shows it, or null for one that is not
     * installed or not visible to this app (see `<queries>` in the manifest).
     */
    fun appLabel(context: Context, packageName: String): String? =
        try {
            val packages = context.packageManager
            packages.getApplicationLabel(packages.getApplicationInfo(packageName, 0)).toString()
        } catch (e: PackageManager.NameNotFoundException) {
            null
        }

    private fun originsOf(source: String?): Set<DataOrigin> =
        if (source == null) emptySet() else setOf(DataOrigin(source))
}
