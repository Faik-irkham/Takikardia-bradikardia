package com.example.health_data

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.BloodGlucoseRecord
import androidx.health.connect.client.records.BloodPressureRecord
import androidx.health.connect.client.records.BodyTemperatureRecord
import androidx.health.connect.client.records.HeartRateRecord
import androidx.health.connect.client.records.OxygenSaturationRecord
import androidx.health.connect.client.records.SleepSessionRecord
import androidx.health.connect.client.records.StepsRecord
import androidx.health.connect.client.records.DistanceRecord
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.time.TimeRangeFilter
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.Instant

// ─── FitCloud SDK imports (dinonaktifkan, diganti Google Health Connect) ───────
// import android.bluetooth.BluetoothDevice
// import android.provider.Settings
// import com.topstep.fitcloud.sdk.v2.FcConnector
// import com.topstep.fitcloud.sdk.v2.FcSDK
// import com.topstep.fitcloud.sdk.v2.features.FcDataFeature
// import com.topstep.fitcloud.sdk.v2.features.FcSettingsFeature
// import com.topstep.fitcloud.sdk.v2.model.data.FcBloodPressureData
// import com.topstep.fitcloud.sdk.v2.model.data.FcBloodPressureMeasureData
// import com.topstep.fitcloud.sdk.v2.model.data.FcHeartRateData
// import com.topstep.fitcloud.sdk.v2.model.data.FcOxygenData
// import com.topstep.fitcloud.sdk.v2.model.data.FcStepData
// import com.topstep.fitcloud.sdk.v2.model.data.FcSleepData
// import com.topstep.fitcloud.sdk.v2.model.data.FcSleepItem
// import com.topstep.fitcloud.sdk.v2.model.data.FcSyncData
// import com.topstep.fitcloud.sdk.v2.model.data.FcSyncDataType
// import com.topstep.fitcloud.sdk.v2.model.data.FcTemperatureData
// import com.topstep.fitcloud.sdk.v2.model.data.FcTodayTotalData
// import com.topstep.wearkit.base.connector.AuthMode
// import com.topstep.wearkit.base.connector.ConnectorState
// import com.topstep.wearkit.base.scanner.ScanResult
// import java.util.concurrent.Executors
// import java.util.concurrent.TimeUnit
// import java.util.zip.CRC32
// import kotlin.math.max
// import kotlin.math.min
// ──────────────────────────────────────────────────────────────────────────────

class MainActivity : FlutterFragmentActivity() {

	companion object {
		private const val CHANNEL_NAME = "com.example.health_data/fitcloud_bridge"
		private const val METHOD_ENSURE_BLE_PERMISSIONS = "ensureBlePermissions"
		private const val METHOD_FETCH_NATIVE_METRICS_FALLBACK = "fetchNativeMetricsFallback"
		private const val REQUEST_BLE_PERMISSION_CODE = 9071

		// ─── FitCloud SDK constants (dinonaktifkan) ───────────────────────────
		// private const val CONNECT_TIMEOUT_SECONDS = 45L
		// private const val CONNECT_RECOVERY_WAIT_SECONDS = 20L
		// private const val SCAN_DURATION_SECONDS = 8L
		// private const val MAX_CONNECT_CANDIDATES = 2
		// private const val REALTIME_SPARSE_SYNC_MIN_INTERVAL_SECONDS = 90L
		// private const val DEFAULT_SEX_IS_MALE = true
		// private const val DEFAULT_AGE = 30
		// private const val DEFAULT_HEIGHT_CM = 170f
		// private const val DEFAULT_WEIGHT_KG = 65f
		// private const val SOURCE_LATEST = "fitcloud_sdk_latest"
		// private const val SOURCE_SYNC = "fitcloud_sdk_sync"
		// ─────────────────────────────────────────────────────────────────────

		private const val SOURCE_HEALTH_CONNECT = "health_connect"
	}

	// ─── FitCloud SDK data class (dinonaktifkan) ───────────────────────────────
	// private data class ConnectCandidate(
	//     val address: String,
	//     val name: String?,
	//     val source: String,
	// )
	// ──────────────────────────────────────────────────────────────────────────

	// ─── FitCloud SDK fields (dinonaktifkan) ──────────────────────────────────
	// private val ioExecutor = Executors.newSingleThreadExecutor()
	// private var lastRealtimeSparseSyncAtMillis: Long = 0L
	// ──────────────────────────────────────────────────────────────────────────

	private var pendingBlePermissionResult: MethodChannel.Result? = null
	private val mainScope = CoroutineScope(Dispatchers.Main)

	// Health Connect permissions launcher
	private val healthConnectPermissionLauncher = registerForActivityResult(
		ActivityResultContracts.RequestMultiplePermissions()
	) { /* permissions handled via HealthConnectClient */ }

	override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
		super.configureFlutterEngine(flutterEngine)

		MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_NAME)
			.setMethodCallHandler { call, result ->
				when (call.method) {
					METHOD_ENSURE_BLE_PERMISSIONS -> handleEnsureBlePermissions(result)

					METHOD_FETCH_NATIVE_METRICS_FALLBACK -> {
						handleFetchNativeMetricsFallback(call, result)
					}

					else -> result.notImplemented()
				}
			}
	}

	override fun onDestroy() {
		pendingBlePermissionResult?.error(
			"BLE_PERMISSION_REQUEST_CANCELLED",
			"Activity ditutup sebelum permission BLE selesai",
			null,
		)
		pendingBlePermissionResult = null

		// ─── FitCloud SDK cleanup (dinonaktifkan) ─────────────────────────────
		// ioExecutor.shutdownNow()
		// ─────────────────────────────────────────────────────────────────────

		super.onDestroy()
	}

	override fun onRequestPermissionsResult(
		requestCode: Int,
		permissions: Array<out String>,
		grantResults: IntArray,
	) {
		if (requestCode == REQUEST_BLE_PERMISSION_CODE) {
			val granted = grantResults.isNotEmpty() && grantResults.all { grantResult ->
				grantResult == PackageManager.PERMISSION_GRANTED
			}
			pendingBlePermissionResult?.success(granted)
			pendingBlePermissionResult = null
			return
		}

		super.onRequestPermissionsResult(requestCode, permissions, grantResults)
	}

	private fun handleEnsureBlePermissions(result: MethodChannel.Result) {
		if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
			result.success(true)
			return
		}

		val requiredPermissions = requiredBlePermissions()
		if (requiredPermissions.isEmpty()) {
			result.success(true)
			return
		}

		val deniedPermissions = requiredPermissions.filter { permission ->
			ContextCompat.checkSelfPermission(this, permission) != PackageManager.PERMISSION_GRANTED
		}

		if (deniedPermissions.isEmpty()) {
			result.success(true)
			return
		}

		if (pendingBlePermissionResult != null) {
			result.error(
				"BLE_PERMISSION_REQUEST_IN_PROGRESS",
				"Request permission BLE masih berjalan",
				null,
			)
			return
		}

		pendingBlePermissionResult = result
		ActivityCompat.requestPermissions(
			this,
			deniedPermissions.toTypedArray(),
			REQUEST_BLE_PERMISSION_CODE,
		)
	}

	private fun requiredBlePermissions(): List<String> {
		return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
			listOf(
				Manifest.permission.BLUETOOTH_SCAN,
				Manifest.permission.BLUETOOTH_CONNECT,
			)
		} else {
			listOf(Manifest.permission.ACCESS_FINE_LOCATION)
		}
	}

	// ─── Health Connect: required read permissions ─────────────────────────────
	private fun healthConnectReadPermissions(): Set<String> {
		return setOf(
			HealthPermission.getReadPermission(HeartRateRecord::class),
			HealthPermission.getReadPermission(StepsRecord::class),
			HealthPermission.getReadPermission(DistanceRecord::class),
			HealthPermission.getReadPermission(BloodPressureRecord::class),
			HealthPermission.getReadPermission(OxygenSaturationRecord::class),
			HealthPermission.getReadPermission(BodyTemperatureRecord::class),
			HealthPermission.getReadPermission(SleepSessionRecord::class),
			HealthPermission.getReadPermission(BloodGlucoseRecord::class),
		)
	}
	// ──────────────────────────────────────────────────────────────────────────

	private fun handleFetchNativeMetricsFallback(
		call: MethodCall,
		result: MethodChannel.Result,
	) {
		val startTimeMillis = (call.argument<Number>("startTimeMillis") ?: 0L).toLong()
		val endTimeMillis =
			(call.argument<Number>("endTimeMillis") ?: System.currentTimeMillis()).toLong()

		// ─── FitCloud realtimeOnly param (dinonaktifkan) ──────────────────────
		// val realtimeOnly = call.argument<Boolean>("realtimeOnly") == true
		// ─────────────────────────────────────────────────────────────────────

		mainScope.launch {
			try {
				val payload = fetchFromHealthConnect(startTimeMillis, endTimeMillis)
				result.success(payload)
			} catch (error: Throwable) {
				result.error(
					"HEALTH_CONNECT_FETCH_FAILED",
					error.message,
					error.stackTraceToString(),
				)
			}
		}
	}

	// ─── Google Health Connect: fetch metrics ──────────────────────────────────
	private suspend fun fetchFromHealthConnect(
		startTimeMillis: Long,
		endTimeMillis: Long,
	): Map<String, Any> = withContext(Dispatchers.IO) {
		val metricRows = mutableListOf<Map<String, Any>>()
		val errors = mutableListOf<String>()

		val client = try {
			HealthConnectClient.getOrCreate(applicationContext)
		} catch (e: Exception) {
			errors.add("Health Connect tidak tersedia: ${e.message}")
			return@withContext mapOf(
				"connected" to false,
				"connectionState" to "UNAVAILABLE",
				"metrics" to emptyList<Map<String, Any>>(),
				"errors" to errors,
			)
		}

		// Cek ketersediaan Health Connect SDK
		val sdkStatus = HealthConnectClient.getSdkStatus(applicationContext)
		if (sdkStatus != HealthConnectClient.SDK_AVAILABLE) {
			errors.add("Health Connect SDK tidak tersedia (status=$sdkStatus)")
			return@withContext mapOf(
				"connected" to false,
				"connectionState" to "SDK_UNAVAILABLE",
				"metrics" to emptyList<Map<String, Any>>(),
				"errors" to errors,
			)
		}

		// Cek permission yang sudah diberikan
		val grantedPermissions = try {
			client.permissionController.getGrantedPermissions()
		} catch (e: Exception) {
			errors.add("Gagal cek permission Health Connect: ${e.message}")
			emptySet()
		}

		val timeRange = TimeRangeFilter.between(
			Instant.ofEpochMilli(startTimeMillis),
			Instant.ofEpochMilli(endTimeMillis),
		)

		// ── Heart Rate ────────────────────────────────────────────────────────
		if (HealthPermission.getReadPermission(HeartRateRecord::class) in grantedPermissions) {
			try {
				val response = client.readRecords(
					ReadRecordsRequest(HeartRateRecord::class, timeRange),
				)
				for (record in response.records) {
					for (sample in record.samples) {
						addMetricRow(
							metricRows = metricRows,
							type = "heart_rate",
							value = sample.beatsPerMinute.toDouble(),
							timestampMillis = sample.time.toEpochMilli(),
							source = SOURCE_HEALTH_CONNECT,
						)
					}
				}
				errors.add("heart_rate: ${response.records.sumOf { it.samples.size }} samples")
			} catch (e: Exception) {
				errors.add("heart_rate gagal: ${e.message}")
			}
		} else {
			errors.add("heart_rate: permission belum diberikan")
		}

		// ── Steps ─────────────────────────────────────────────────────────────
		if (HealthPermission.getReadPermission(StepsRecord::class) in grantedPermissions) {
			try {
				val response = client.readRecords(
					ReadRecordsRequest(StepsRecord::class, timeRange),
				)
				for (record in response.records) {
					addMetricRow(
						metricRows = metricRows,
						type = "steps",
						value = record.count.toDouble(),
						timestampMillis = record.startTime.toEpochMilli(),
						source = SOURCE_HEALTH_CONNECT,
					)
				}
				errors.add("steps: ${response.records.size} records")
			} catch (e: Exception) {
				errors.add("steps gagal: ${e.message}")
			}
		} else {
			errors.add("steps: permission belum diberikan")
		}

		// ── Distance ──────────────────────────────────────────────────────────
		if (HealthPermission.getReadPermission(DistanceRecord::class) in grantedPermissions) {
			try {
				val response = client.readRecords(
					ReadRecordsRequest(DistanceRecord::class, timeRange),
				)
				for (record in response.records) {
					addMetricRow(
						metricRows = metricRows,
						type = "distance",
						value = record.distance.inMeters,
						timestampMillis = record.startTime.toEpochMilli(),
						source = SOURCE_HEALTH_CONNECT,
					)
				}
				errors.add("distance: ${response.records.size} records")
			} catch (e: Exception) {
				errors.add("distance gagal: ${e.message}")
			}
		} else {
			errors.add("distance: permission belum diberikan")
		}

		// ── Blood Pressure ────────────────────────────────────────────────────
		if (HealthPermission.getReadPermission(BloodPressureRecord::class) in grantedPermissions) {
			try {
				val response = client.readRecords(
					ReadRecordsRequest(BloodPressureRecord::class, timeRange),
				)
				for (record in response.records) {
					// Systolic
					addMetricRow(
						metricRows = metricRows,
						type = "blood_pressure_systolic",
						value = record.systolic.inMillimetersOfMercury,
						timestampMillis = record.time.toEpochMilli(),
						source = SOURCE_HEALTH_CONNECT,
					)
					// Diastolic
					addMetricRow(
						metricRows = metricRows,
						type = "blood_pressure_diastolic",
						value = record.diastolic.inMillimetersOfMercury,
						timestampMillis = record.time.toEpochMilli(),
						source = SOURCE_HEALTH_CONNECT,
					)
				}
				errors.add("blood_pressure: ${response.records.size} records")
			} catch (e: Exception) {
				errors.add("blood_pressure gagal: ${e.message}")
			}
		} else {
			errors.add("blood_pressure: permission belum diberikan")
		}

		// ── Oxygen Saturation (SpO2) ──────────────────────────────────────────
		if (HealthPermission.getReadPermission(OxygenSaturationRecord::class) in grantedPermissions) {
			try {
				val response = client.readRecords(
					ReadRecordsRequest(OxygenSaturationRecord::class, timeRange),
				)
				for (record in response.records) {
					addMetricRow(
						metricRows = metricRows,
						type = "oxygen_saturation",
						value = record.percentage.value,
						timestampMillis = record.time.toEpochMilli(),
						source = SOURCE_HEALTH_CONNECT,
					)
				}
				errors.add("oxygen_saturation: ${response.records.size} records")
			} catch (e: Exception) {
				errors.add("oxygen_saturation gagal: ${e.message}")
			}
		} else {
			errors.add("oxygen_saturation: permission belum diberikan")
		}

		// ── Body Temperature ──────────────────────────────────────────────────
		if (HealthPermission.getReadPermission(BodyTemperatureRecord::class) in grantedPermissions) {
			try {
				val response = client.readRecords(
					ReadRecordsRequest(BodyTemperatureRecord::class, timeRange),
				)
				for (record in response.records) {
					addMetricRow(
						metricRows = metricRows,
						type = "body_temperature",
						value = record.temperature.inCelsius,
						timestampMillis = record.time.toEpochMilli(),
						source = SOURCE_HEALTH_CONNECT,
					)
				}
				errors.add("body_temperature: ${response.records.size} records")
			} catch (e: Exception) {
				errors.add("body_temperature gagal: ${e.message}")
			}
		} else {
			errors.add("body_temperature: permission belum diberikan")
		}

		// ── Sleep ─────────────────────────────────────────────────────────────
		if (HealthPermission.getReadPermission(SleepSessionRecord::class) in grantedPermissions) {
			try {
				val response = client.readRecords(
					ReadRecordsRequest(SleepSessionRecord::class, timeRange),
				)
				for (record in response.records) {
					val durationMinutes = (record.endTime.toEpochMilli() - record.startTime.toEpochMilli()) / 60000.0
					if (durationMinutes > 0.0) {
						addMetricRow(
							metricRows = metricRows,
							type = "sleep",
							value = durationMinutes,
							timestampMillis = record.startTime.toEpochMilli(),
							source = SOURCE_HEALTH_CONNECT,
						)
					}
				}
				errors.add("sleep: ${response.records.size} records")
			} catch (e: Exception) {
				errors.add("sleep gagal: ${e.message}")
			}
		} else {
			errors.add("sleep: permission belum diberikan")
		}

		// ── Blood Glucose ─────────────────────────────────────────────────────
		if (HealthPermission.getReadPermission(BloodGlucoseRecord::class) in grantedPermissions) {
			try {
				val response = client.readRecords(
					ReadRecordsRequest(BloodGlucoseRecord::class, timeRange),
				)
				for (record in response.records) {
					addMetricRow(
						metricRows = metricRows,
						type = "blood_glucose",
						value = record.level.inMillimolesPerLiter,
						timestampMillis = record.time.toEpochMilli(),
						source = SOURCE_HEALTH_CONNECT,
					)
				}
				errors.add("blood_glucose: ${response.records.size} records")
			} catch (e: Exception) {
				errors.add("blood_glucose gagal: ${e.message}")
			}
		} else {
			errors.add("blood_glucose: permission belum diberikan")
		}

		val deduplicatedMetrics = metricRows
			.distinctBy { row ->
				"${row["type"]}|${row["timestamp"]}|${row["value"]}|${row["source"]}"
			}
			.sortedBy { row -> (row["timestamp"] as Number).toLong() }

		mapOf(
			"connected" to true,
			"connectionState" to "HEALTH_CONNECT",
			"metrics" to deduplicatedMetrics,
			"errors" to errors,
		)
	}
	// ──────────────────────────────────────────────────────────────────────────

	// ─── FitCloud SDK methods (semua dinonaktifkan) ────────────────────────────
	//
	// private fun fetchNativeMetricsFallback(...): Map<String, Any> { ... }
	// private fun collectRealtimeSupplementalData(...) { ... }
	// private fun ensureConnectorConnected(...): ConnectorState { ... }
	// private fun buildConnectCandidates(...): List<ConnectCandidate> { ... }
	// private fun safeConnectedDevices(...): List<BluetoothDevice> { ... }
	// private fun safeBondedDevices(...): List<BluetoothDevice> { ... }
	// private fun scanFitCloudDevices(...): List<ScanResult> { ... }
	// private fun prioritizeDevices(...): List<BluetoothDevice> { ... }
	// private fun isLikelyFitCloudName(name: String?): Boolean { ... }
	// private fun buildBridgeUserId(): String { ... }
	// private fun tryConnectCandidate(...): ConnectorState { ... }
	// private fun isConnectionInProgress(state: ConnectorState): Boolean { ... }
	// private fun waitForConnectionState(...): ConnectorState { ... }
	// private fun safeCloseConnector(...) { ... }
	// private fun collectLatestHealthData(...) { ... }
	// private fun collectSyncedHealthData(...) { ... }
	// private fun collectSyncDataPacket(...): Int { ... }
	// private fun collectStepData(...) { ... }
	// private fun collectHeartRateData(...) { ... }
	// private fun collectBloodPressureData(...) { ... }
	// private fun collectTemperatureData(...) { ... }
	// private fun collectOxygenData(...) { ... }
	// private fun collectSleepData(...) { ... }
	// private fun collectTodayTotalSleepData(...) { ... }
	// private fun collectTodayTotalData(...) { ... }
	// private fun calculateSleepMinutes(...): Double { ... }
	// private fun normalizeTemperatureValue(rawValue: Double): Double? { ... }
	// private fun normalizeOxygenValue(rawValue: Double): Double? { ... }
	// private fun syncTypeName(type: Int): String { ... }
	// private fun hasMetricRow(...): Boolean { ... }
	// private fun resolveSleepTimestamp(...): Long { ... }
	// private fun normalizeTimestamp(rawTimestamp: Long): Long { ... }
	// private fun isWithinRange(...): Boolean { ... }
	//
	// ──────────────────────────────────────────────────────────────────────────

	private fun addMetricRow(
		metricRows: MutableList<Map<String, Any>>,
		type: String,
		value: Double,
		timestampMillis: Long,
		source: String,
	) {
		if (value <= 0.0 || timestampMillis <= 0L) {
			return
		}

		metricRows.add(
			mapOf(
				"type" to type,
				"value" to value,
				"timestamp" to timestampMillis,
				"source" to source,
			),
		)
	}
}
