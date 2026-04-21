package com.example.health_data

import android.Manifest
import android.bluetooth.BluetoothDevice
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.topstep.fitcloud.sdk.v2.FcConnector
import com.topstep.fitcloud.sdk.v2.FcSDK
import com.topstep.fitcloud.sdk.v2.features.FcDataFeature
import com.topstep.fitcloud.sdk.v2.features.FcSettingsFeature
import com.topstep.fitcloud.sdk.v2.model.data.FcBloodPressureData
import com.topstep.fitcloud.sdk.v2.model.data.FcBloodPressureMeasureData
import com.topstep.fitcloud.sdk.v2.model.data.FcHeartRateData
import com.topstep.fitcloud.sdk.v2.model.data.FcOxygenData
import com.topstep.fitcloud.sdk.v2.model.data.FcStepData
import com.topstep.fitcloud.sdk.v2.model.data.FcSleepData
import com.topstep.fitcloud.sdk.v2.model.data.FcSleepItem
import com.topstep.fitcloud.sdk.v2.model.data.FcSyncData
import com.topstep.fitcloud.sdk.v2.model.data.FcSyncDataType
import com.topstep.fitcloud.sdk.v2.model.data.FcTemperatureData
import com.topstep.fitcloud.sdk.v2.model.data.FcTodayTotalData
import com.topstep.wearkit.base.connector.AuthMode
import com.topstep.wearkit.base.connector.ConnectorState
import com.topstep.wearkit.base.scanner.ScanResult
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.zip.CRC32
import kotlin.math.max
import kotlin.math.min

class MainActivity : FlutterFragmentActivity() {

	companion object {
		private const val CHANNEL_NAME = "com.example.health_data/fitcloud_bridge"
		private const val METHOD_ENSURE_BLE_PERMISSIONS = "ensureBlePermissions"
		private const val METHOD_FETCH_NATIVE_METRICS_FALLBACK = "fetchNativeMetricsFallback"
		private const val REQUEST_BLE_PERMISSION_CODE = 9071
		private const val CONNECT_TIMEOUT_SECONDS = 45L
		private const val CONNECT_RECOVERY_WAIT_SECONDS = 20L
		private const val SCAN_DURATION_SECONDS = 8L
		private const val MAX_CONNECT_CANDIDATES = 2
		private const val REALTIME_SPARSE_SYNC_MIN_INTERVAL_SECONDS = 90L
		private const val DEFAULT_SEX_IS_MALE = true
		private const val DEFAULT_AGE = 30
		private const val DEFAULT_HEIGHT_CM = 170f
		private const val DEFAULT_WEIGHT_KG = 65f
		private const val SOURCE_LATEST = "fitcloud_sdk_latest"
		private const val SOURCE_SYNC = "fitcloud_sdk_sync"
	}

	private data class ConnectCandidate(
		val address: String,
		val name: String?,
		val source: String,
	)

	private val ioExecutor = Executors.newSingleThreadExecutor()
	private var pendingBlePermissionResult: MethodChannel.Result? = null
	private var lastRealtimeSparseSyncAtMillis: Long = 0L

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
		ioExecutor.shutdownNow()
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

	private fun handleFetchNativeMetricsFallback(
		call: MethodCall,
		result: MethodChannel.Result,
	) {
		val startTimeMillis = (call.argument<Number>("startTimeMillis") ?: 0L).toLong()
		val endTimeMillis =
			(call.argument<Number>("endTimeMillis") ?: System.currentTimeMillis()).toLong()
		val realtimeOnly = call.argument<Boolean>("realtimeOnly") == true

		ioExecutor.execute {
			try {
				val payload = fetchNativeMetricsFallback(startTimeMillis, endTimeMillis, realtimeOnly)
				runOnUiThread {
					result.success(payload)
				}
			} catch (error: Throwable) {
				runOnUiThread {
					result.error(
						"FITCLOUD_NATIVE_FETCH_FAILED",
						error.message,
						error.stackTraceToString(),
					)
				}
			}
		}
	}

	private fun fetchNativeMetricsFallback(
		startTimeMillis: Long,
		endTimeMillis: Long,
		realtimeOnly: Boolean,
	): Map<String, Any> {
		val app = application as? HealthDataApplication
		if (app == null) {
			return mapOf(
				"connected" to false,
				"connectionState" to "UNKNOWN",
				"metrics" to emptyList<Map<String, Any>>(),
				"errors" to listOf("HealthDataApplication tidak terdeteksi"),
			)
		}

		val fcSdk = app.fcSdk
		val connector = fcSdk.connector
		var connectionState = connector.getConnectorState()
		val metricRows = mutableListOf<Map<String, Any>>()
		val errors = mutableListOf<String>()

		if (connectionState != ConnectorState.CONNECTED) {
			connectionState = ensureConnectorConnected(fcSdk, connector, errors)
		}

		if (connectionState != ConnectorState.CONNECTED && isConnectionInProgress(connectionState)) {
			errors.add("Connector masih ${connectionState.name}, tunggu selesai koneksi")
			connectionState = waitForConnectionState(connector, CONNECT_TIMEOUT_SECONDS)
		}

		if (connectionState != ConnectorState.CONNECTED) {
			errors.add("FitCloud connector belum connected (${connectionState.name})")
			return mapOf(
				"connected" to false,
				"connectionState" to connectionState.name,
				"metrics" to metricRows,
				"errors" to errors,
			)
		}

		val settingsFeature = connector.settingsFeature()
		val dataFeature = connector.dataFeature()

		collectLatestHealthData(
			settingsFeature = settingsFeature,
			endTimeMillis = endTimeMillis,
			metricRows = metricRows,
			errors = errors,
		)

		if (!realtimeOnly) {
			collectSyncedHealthData(
				dataFeature = dataFeature,
				startTimeMillis = startTimeMillis,
				endTimeMillis = endTimeMillis,
				metricRows = metricRows,
				errors = errors,
			)
		} else {
			errors.add("Realtime mode: sync berat dilewati, mencoba sync ringan SpO2/suhu")
			collectRealtimeSupplementalData(
				dataFeature = dataFeature,
				startTimeMillis = startTimeMillis,
				endTimeMillis = endTimeMillis,
				metricRows = metricRows,
				errors = errors,
			)
		}

		if (!hasMetricRow(metricRows, "body_temperature") || !hasMetricRow(metricRows, "oxygen_saturation")) {
			errors.add("Metrik latest belum lengkap, requestLatestHealthData ulang setelah sync")
			collectLatestHealthData(
				settingsFeature = settingsFeature,
				endTimeMillis = endTimeMillis,
				metricRows = metricRows,
				errors = errors,
			)
		}

		val deduplicatedMetrics = metricRows
			.distinctBy { row ->
				"${row["type"]}|${row["timestamp"]}|${row["value"]}|${row["source"]}"
			}
			.sortedBy { row -> (row["timestamp"] as Number).toLong() }

		return mapOf(
			"connected" to true,
			"connectionState" to ConnectorState.CONNECTED.name,
			"metrics" to deduplicatedMetrics,
			"errors" to errors,
		)
	}

	private fun collectRealtimeSupplementalData(
		dataFeature: FcDataFeature,
		startTimeMillis: Long,
		endTimeMillis: Long,
		metricRows: MutableList<Map<String, Any>>,
		errors: MutableList<String>,
	) {
		val now = System.currentTimeMillis()
		val throttleMillis = REALTIME_SPARSE_SYNC_MIN_INTERVAL_SECONDS * 1000L
		if (now - lastRealtimeSparseSyncAtMillis < throttleMillis) {
			errors.add("Realtime sparse sync dilewati karena throttle ${REALTIME_SPARSE_SYNC_MIN_INTERVAL_SECONDS}s")
			return
		}

		lastRealtimeSparseSyncAtMillis = now

		val sparseTypes = intArrayOf(
			FcSyncDataType.OXYGEN,
			FcSyncDataType.OXYGEN_MEASURE,
			FcSyncDataType.TEMPERATURE,
			FcSyncDataType.TEMPERATURE_MEASURE,
		)

		for (syncType in sparseTypes) {
			try {
				val packet = dataFeature
					.syncItem(syncType)
					.timeout(20, TimeUnit.SECONDS)
					.blockingGet()

				val added = collectSyncDataPacket(
					syncData = packet,
					startTimeMillis = startTimeMillis,
					endTimeMillis = endTimeMillis,
					metricRows = metricRows,
				)

				errors.add("realtime syncItem($syncType/${syncTypeName(syncType)}) added=$added")
			} catch (error: Throwable) {
				errors.add("realtime syncItem($syncType/${syncTypeName(syncType)}) gagal: ${error.message ?: error.javaClass.simpleName}")
			}
		}
	}

	private fun ensureConnectorConnected(
		fcSdk: FcSDK,
		connector: FcConnector,
		errors: MutableList<String>,
	): ConnectorState {
		var state = connector.getConnectorState()
		if (state == ConnectorState.CONNECTED) {
			return state
		}

		if (!fcSdk.bluetoothHelper.isAdapterEnabled()) {
			errors.add("Bluetooth belum aktif di perangkat")
			return state
		}

		if (isConnectionInProgress(state)) {
			errors.add("Connector sedang ${state.name}, menunggu koneksi")
			state = waitForConnectionState(connector, CONNECT_TIMEOUT_SECONDS)
			if (isConnectionInProgress(state)) {
				errors.add("Connector masih ${state.name} setelah tunggu awal, reset koneksi")
				safeCloseConnector(connector, errors, "stuck di ${state.name} sebelum reconnect")
				state = connector.getConnectorState()
			}
		}

		val userId = buildBridgeUserId()
		val attemptedAddresses = mutableSetOf<String>()

		val heldDevice = connector.getDevice()
		if (heldDevice != null) {
			errors.add("Mencoba reconnect device tersimpan: ${heldDevice.address}")
			try {
				connector.reconnect()
				state = waitForConnectionState(connector, CONNECT_TIMEOUT_SECONDS)
				if (state == ConnectorState.CONNECTED) {
					return ConnectorState.CONNECTED
				}
				if (isConnectionInProgress(state)) {
					errors.add("Reconnect device tersimpan masih ${state.name}, reset sebelum kandidat lain")
					safeCloseConnector(connector, errors, "reconnect tersimpan tidak resolve")
				}
			} catch (error: Throwable) {
				errors.add(
					"Reconnect device tersimpan gagal: ${error.message ?: error.javaClass.simpleName}",
				)
			}
			state = connector.getConnectorState()
		}

		val candidates = buildConnectCandidates(fcSdk, errors)
		if (candidates.isEmpty()) {
			errors.add("Tidak ada kandidat device FitCloud untuk dicoba")
			return connector.getConnectorState()
		}

		errors.add(
			"Kandidat connect: ${candidates.take(MAX_CONNECT_CANDIDATES).joinToString { candidate -> "${candidate.address}/${candidate.name ?: "unknown"}(${candidate.source})" }}",
		)

		for (candidate in candidates.take(MAX_CONNECT_CANDIDATES)) {
			val candidateState = tryConnectCandidate(
				connector = connector,
				candidate = candidate,
				userId = userId,
				attemptedAddresses = attemptedAddresses,
				errors = errors,
			)

			if (candidateState == ConnectorState.CONNECTED) {
				return ConnectorState.CONNECTED
			}

			if (isConnectionInProgress(candidateState)) {
				errors.add(
					"Koneksi ke ${candidate.address} masih ${candidateState.name}, tunggu recovery ${CONNECT_RECOVERY_WAIT_SECONDS}s",
				)

				val resolvedState = waitForConnectionState(connector, CONNECT_RECOVERY_WAIT_SECONDS)
				if (resolvedState == ConnectorState.CONNECTED) {
					errors.add("Connected setelah recovery wait pada ${candidate.address}")
					return ConnectorState.CONNECTED
				}

				if (isConnectionInProgress(resolvedState)) {
					errors.add(
						"State tetap ${resolvedState.name} pada ${candidate.address}, reset lalu coba kandidat berikutnya",
					)
					safeCloseConnector(
						connector,
						errors,
						"kandidat ${candidate.address} stuck di ${resolvedState.name}",
					)
					continue
				}
			}
		}

		return connector.getConnectorState()
	}

	private fun buildConnectCandidates(
		fcSdk: FcSDK,
		errors: MutableList<String>,
	): List<ConnectCandidate> {
		val candidates = mutableListOf<ConnectCandidate>()
		val scanCandidates = scanFitCloudDevices(fcSdk, errors)

		for (scanResult in scanCandidates) {
			candidates.add(
				ConnectCandidate(
					address = scanResult.address,
					name = scanResult.name,
					source = "scanner",
				),
			)
		}

		val connectedDevices = prioritizeDevices(safeConnectedDevices(fcSdk, errors))
		for (device in connectedDevices) {
			if (!isLikelyFitCloudName(device.name) && scanCandidates.isNotEmpty()) {
				continue
			}
			candidates.add(
				ConnectCandidate(
					address = device.address,
					name = device.name,
					source = "connected_devices",
				),
			)
		}

		val bondedDevices = prioritizeDevices(safeBondedDevices(fcSdk, errors))
		val bondedLikely = bondedDevices.filter { device ->
			isLikelyFitCloudName(device.name)
		}
		for (device in if (bondedLikely.isNotEmpty()) bondedLikely else bondedDevices.take(1)) {
			candidates.add(
				ConnectCandidate(
					address = device.address,
					name = device.name,
					source = "bonded_devices",
				),
			)
		}

		return candidates
			.filter { candidate -> candidate.address.isNotBlank() }
			.distinctBy { candidate -> candidate.address }
	}

	private fun safeConnectedDevices(
		fcSdk: FcSDK,
		errors: MutableList<String>,
	): List<BluetoothDevice> {
		return try {
			fcSdk.bluetoothHelper.getConnectedDevices().orEmpty()
		} catch (error: Throwable) {
			errors.add(
				"Tidak bisa baca connected devices: ${error.message ?: error.javaClass.simpleName}",
			)
			emptyList()
		}
	}

	private fun safeBondedDevices(
		fcSdk: FcSDK,
		errors: MutableList<String>,
	): List<BluetoothDevice> {
		return try {
			fcSdk.bluetoothHelper.getBondedDevices().orEmpty().toList()
		} catch (error: Throwable) {
			errors.add(
				"Tidak bisa baca bonded devices: ${error.message ?: error.javaClass.simpleName}",
			)
			emptyList()
		}
	}

	private fun scanFitCloudDevices(
		fcSdk: FcSDK,
		errors: MutableList<String>,
	): List<ScanResult> {
		return try {
			fcSdk.scanner
				.scan(SCAN_DURATION_SECONDS, TimeUnit.SECONDS, false, true)
				.toList()
				.timeout(SCAN_DURATION_SECONDS + 5, TimeUnit.SECONDS)
				.blockingGet()
				.filter { result -> result.address.isNotBlank() }
				.distinctBy { result -> result.address }
				.sortedByDescending { result -> result.rssi }
		} catch (error: Throwable) {
			errors.add("Scan FitCloud gagal: ${error.message ?: error.javaClass.simpleName}")
			emptyList()
		}
	}

	private fun prioritizeDevices(devices: List<BluetoothDevice>): List<BluetoothDevice> {
		return devices.sortedByDescending { device ->
			if (isLikelyFitCloudName(device.name)) 1 else 0
		}
	}

	private fun isLikelyFitCloudName(name: String?): Boolean {
		val normalized = name?.lowercase() ?: return false
		return normalized.contains("fit") ||
			normalized.contains("watch") ||
			normalized.contains("band")
	}

	private fun buildBridgeUserId(): String {
		val androidId = Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID)
		val seed = if (androidId.isNullOrBlank()) "health_data" else androidId
		val crc = CRC32().apply {
			update(seed.toByteArray())
		}.value
		return crc.toString()
	}

	private fun tryConnectCandidate(
		connector: FcConnector,
		candidate: ConnectCandidate,
		userId: String,
		attemptedAddresses: MutableSet<String>,
		errors: MutableList<String>,
	): ConnectorState {
		val address = candidate.address
		if (address.isBlank()) {
			return connector.getConnectorState()
		}

		if (!attemptedAddresses.add(address)) {
			return connector.getConnectorState()
		}

		try {
			val heldAddress = connector.getDevice()?.address
			if (heldAddress != null && heldAddress != address) {
				connector.close()
			}
		} catch (_: Throwable) {
		}

		return try {
			connector.setAutoCreateBond(true)
			connector.connect(
				address,
				AuthMode.AUTO,
				userId,
				candidate.name ?: "",
				DEFAULT_SEX_IS_MALE,
				DEFAULT_AGE,
				DEFAULT_HEIGHT_CM,
				DEFAULT_WEIGHT_KG,
			)

			val state = waitForConnectionState(connector, CONNECT_TIMEOUT_SECONDS)
			if (state == ConnectorState.CONNECTED) {
				errors.add(
					"Connected ke $address (${candidate.name ?: "unknown"}) via ${candidate.source}",
				)
				ConnectorState.CONNECTED
			} else {
				val reason = connector.getDisconnectedReason().toString()
				val cause = connector.getDisconnectedCause().toString()
				errors.add(
					"Gagal connect ke $address/${candidate.name ?: "unknown"} via ${candidate.source} (state=$state, reason=$reason, cause=$cause)",
				)
				state
			}
		} catch (error: Throwable) {
			val state = connector.getConnectorState()
			val reason = connector.getDisconnectedReason().toString()
			val cause = connector.getDisconnectedCause().toString()
			errors.add(
				"Error connect ke $address/${candidate.name ?: "unknown"} via ${candidate.source}: ${error.message ?: error.javaClass.simpleName} (state=$state, reason=$reason, cause=$cause)",
			)
			state
		}
	}

	private fun isConnectionInProgress(state: ConnectorState): Boolean {
		return state == ConnectorState.CONNECTING ||
			state == ConnectorState.PRE_CONNECTED ||
			state == ConnectorState.PRE_CONNECTING
	}

	private fun waitForConnectionState(
		connector: FcConnector,
		timeoutSeconds: Long,
	): ConnectorState {
		val deadline = System.currentTimeMillis() + (timeoutSeconds * 1000L)
		var state = connector.getConnectorState()

		while (System.currentTimeMillis() < deadline) {
			state = connector.getConnectorState()
			if (state == ConnectorState.CONNECTED) {
				return state
			}

			if (!isConnectionInProgress(state)) {
				return state
			}

			try {
				Thread.sleep(1000L)
			} catch (_: InterruptedException) {
				Thread.currentThread().interrupt()
				break
			}
		}

		return connector.getConnectorState()
	}

	private fun safeCloseConnector(
		connector: FcConnector,
		errors: MutableList<String>,
		reason: String,
	) {
		try {
			connector.close()
			errors.add("connector.close() dipanggil: $reason")
		} catch (error: Throwable) {
			errors.add(
				"connector.close() gagal ($reason): ${error.message ?: error.javaClass.simpleName}",
			)
		}
	}

	private fun collectLatestHealthData(
		settingsFeature: FcSettingsFeature,
		endTimeMillis: Long,
		metricRows: MutableList<Map<String, Any>>,
		errors: MutableList<String>,
	) {
		try {
			val latest = settingsFeature
				.requestLatestHealthData()
				.timeout(20, TimeUnit.SECONDS)
				.blockingGet()

			val latestTemperatureRaw = when {
				latest.temperatureBody > 0f -> latest.temperatureBody.toDouble()
				latest.temperatureWrist > 0f -> latest.temperatureWrist.toDouble()
				else -> null
			}

			val latestTemperature = latestTemperatureRaw?.let { raw ->
				normalizeTemperatureValue(raw)
			}
			if (latestTemperature != null) {
				addMetricRow(
					metricRows = metricRows,
					type = "body_temperature",
					value = latestTemperature,
					timestampMillis = endTimeMillis,
					source = SOURCE_LATEST,
				)
			}

			val latestOxygen = normalizeOxygenValue(latest.oxygen.toDouble())
			if (latestOxygen != null) {
				addMetricRow(
					metricRows = metricRows,
					type = "oxygen_saturation",
					value = latestOxygen,
					timestampMillis = endTimeMillis,
					source = SOURCE_LATEST,
				)
			}

			if (latest.heartRate > 0) {
				addMetricRow(
					metricRows = metricRows,
					type = "heart_rate",
					value = latest.heartRate.toDouble(),
					timestampMillis = endTimeMillis,
					source = SOURCE_LATEST,
				)
			}

			if (latest.systolicPressure > 0) {
				addMetricRow(
					metricRows = metricRows,
					type = "blood_pressure",
					value = latest.systolicPressure.toDouble(),
					timestampMillis = endTimeMillis,
					source = SOURCE_LATEST,
				)
			}

			if (latest.diastolicPressure > 0) {
				addMetricRow(
					metricRows = metricRows,
					type = "blood_pressure",
					value = latest.diastolicPressure.toDouble(),
					timestampMillis = endTimeMillis,
					source = SOURCE_LATEST,
				)
			}
		} catch (error: Throwable) {
			errors.add("requestLatestHealthData gagal: ${error.message ?: error.javaClass.simpleName}")
		}
	}

	private fun collectSyncedHealthData(
		dataFeature: FcDataFeature,
		startTimeMillis: Long,
		endTimeMillis: Long,
		metricRows: MutableList<Map<String, Any>>,
		errors: MutableList<String>,
	) {
		val syncTypes = intArrayOf(
			FcSyncDataType.STEP,
			FcSyncDataType.TODAY_TOTAL_DATA,
			FcSyncDataType.HEART_RATE,
			FcSyncDataType.HEART_RATE_MEASURE,
			FcSyncDataType.BLOOD_PRESSURE,
			FcSyncDataType.BLOOD_PRESSURE_MEASURE,
			FcSyncDataType.TEMPERATURE,
			FcSyncDataType.TEMPERATURE_MEASURE,
			FcSyncDataType.OXYGEN,
			FcSyncDataType.OXYGEN_MEASURE,
			FcSyncDataType.SLEEP,
		)

		var supportedSyncTypes: Set<Int>? = null
		try {
			val deviceSyncTypes = dataFeature
				.getSyncTypes()
				.timeout(20, TimeUnit.SECONDS)
				.blockingGet()
			supportedSyncTypes = deviceSyncTypes.toSet()
			errors.add(
				"getSyncTypes: ${deviceSyncTypes.joinToString { type -> "$type/${syncTypeName(type)}" }}",
			)
		} catch (error: Throwable) {
			errors.add(
				"getSyncTypes gagal: ${error.message ?: error.javaClass.simpleName}",
			)
		}

		var syncItemAddedRows = 0

		for (syncType in syncTypes) {
			if (supportedSyncTypes != null && syncType !in supportedSyncTypes) {
				errors.add("syncItem($syncType/${syncTypeName(syncType)}) dilewati karena tidak didukung device")
				continue
			}

			try {
				val syncData = dataFeature
					.syncItem(syncType)
					.timeout(60, TimeUnit.SECONDS)
					.blockingGet()

				val added = collectSyncDataPacket(
					syncData = syncData,
					startTimeMillis = startTimeMillis,
					endTimeMillis = endTimeMillis,
					metricRows = metricRows,
				)
				syncItemAddedRows += added
				errors.add(
					"syncItem($syncType/${syncTypeName(syncType)}) packetType=${syncData.type}/${syncTypeName(syncData.type)} added=$added",
				)
			} catch (error: Throwable) {
				errors.add(
					"syncItem($syncType/${syncTypeName(syncType)}) gagal: ${error.message ?: error.javaClass.simpleName}",
				)
			}
		}

		if (syncItemAddedRows > 0) {
			return
		}

		if (dataFeature.isSyncing()) {
			errors.add("syncData penuh dilewati karena device sedang syncing")
			return
		}

		errors.add("syncItem kosong, mencoba syncData penuh")
		try {
			val syncPackets = dataFeature
				.syncData()
				.timeout(90, TimeUnit.SECONDS)
				.toList()
				.blockingGet()

			var syncDataAddedRows = 0
			for (packet in syncPackets) {
				val added = collectSyncDataPacket(
					syncData = packet,
					startTimeMillis = startTimeMillis,
					endTimeMillis = endTimeMillis,
					metricRows = metricRows,
				)
				syncDataAddedRows += added
				errors.add("syncData packet type=${packet.type}/${syncTypeName(packet.type)} added=$added")
			}

			errors.add("syncData penuh packet=${syncPackets.size}, added=$syncDataAddedRows")
		} catch (error: Throwable) {
			errors.add(
				"syncData penuh gagal: ${error.message ?: error.javaClass.simpleName}",
			)
		}
	}

	private fun collectSyncDataPacket(
		syncData: FcSyncData,
		startTimeMillis: Long,
		endTimeMillis: Long,
		metricRows: MutableList<Map<String, Any>>,
	): Int {
		val beforeSize = metricRows.size

		collectStepData(
			syncData = syncData,
			startTimeMillis = startTimeMillis,
			endTimeMillis = endTimeMillis,
			metricRows = metricRows,
		)

		collectHeartRateData(
			syncData = syncData,
			startTimeMillis = startTimeMillis,
			endTimeMillis = endTimeMillis,
			metricRows = metricRows,
		)

		collectBloodPressureData(
			syncData = syncData,
			startTimeMillis = startTimeMillis,
			endTimeMillis = endTimeMillis,
			metricRows = metricRows,
		)

		collectTemperatureData(
			syncData = syncData,
			startTimeMillis = startTimeMillis,
			endTimeMillis = endTimeMillis,
			metricRows = metricRows,
		)

		collectOxygenData(
			syncData = syncData,
			startTimeMillis = startTimeMillis,
			endTimeMillis = endTimeMillis,
			metricRows = metricRows,
		)

		collectSleepData(
			syncData = syncData,
			startTimeMillis = startTimeMillis,
			endTimeMillis = endTimeMillis,
			metricRows = metricRows,
		)

		collectTodayTotalSleepData(
			syncData = syncData,
			startTimeMillis = startTimeMillis,
			endTimeMillis = endTimeMillis,
			metricRows = metricRows,
		)

		collectTodayTotalData(
			syncData = syncData,
			startTimeMillis = startTimeMillis,
			endTimeMillis = endTimeMillis,
			metricRows = metricRows,
		)

		return metricRows.size - beforeSize
	}

	private fun collectStepData(
		syncData: FcSyncData,
		startTimeMillis: Long,
		endTimeMillis: Long,
		metricRows: MutableList<Map<String, Any>>,
	) {
		val stepRows = mutableListOf<FcStepData>()
		runCatching {
			stepRows.addAll(syncData.toStep().orEmpty())
		}

		for (item in stepRows) {
			val timestamp = normalizeTimestamp(item.timestamp)
			if (!isWithinRange(timestamp, startTimeMillis, endTimeMillis)) {
				continue
			}

			addMetricRow(
				metricRows = metricRows,
				type = "steps",
				value = item.step.toDouble(),
				timestampMillis = timestamp,
				source = SOURCE_SYNC,
			)

			if (item.distance > 0f) {
				addMetricRow(
					metricRows = metricRows,
					type = "distance",
					value = item.distance.toDouble() * 1000.0,
					timestampMillis = timestamp,
					source = SOURCE_SYNC,
				)
			}
		}
	}

	private fun collectHeartRateData(
		syncData: FcSyncData,
		startTimeMillis: Long,
		endTimeMillis: Long,
		metricRows: MutableList<Map<String, Any>>,
	) {
		val heartRateRows = mutableListOf<FcHeartRateData>()
		runCatching {
			heartRateRows.addAll(syncData.toHeartRate().orEmpty())
		}

		for (item in heartRateRows) {
			val timestamp = normalizeTimestamp(item.timestamp)
			if (!isWithinRange(timestamp, startTimeMillis, endTimeMillis)) {
				continue
			}

			addMetricRow(
				metricRows = metricRows,
				type = "heart_rate",
				value = item.heartRate.toDouble(),
				timestampMillis = timestamp,
				source = SOURCE_SYNC,
			)
		}
	}

	private fun collectBloodPressureData(
		syncData: FcSyncData,
		startTimeMillis: Long,
		endTimeMillis: Long,
		metricRows: MutableList<Map<String, Any>>,
	) {
		val bloodPressureRows = mutableListOf<FcBloodPressureData>()
		val bloodPressureMeasureRows = mutableListOf<FcBloodPressureMeasureData>()
		runCatching {
			bloodPressureRows.addAll(syncData.toBloodPressure().orEmpty())
		}
		runCatching {
			bloodPressureMeasureRows.addAll(syncData.toBloodPressureMeasure().orEmpty())
		}

		for (item in bloodPressureRows) {
			val timestamp = normalizeTimestamp(item.timestamp)
			if (!isWithinRange(timestamp, startTimeMillis, endTimeMillis)) {
				continue
			}

			addMetricRow(
				metricRows = metricRows,
				type = "blood_pressure",
				value = item.sbp.toDouble(),
				timestampMillis = timestamp,
				source = SOURCE_SYNC,
			)
			addMetricRow(
				metricRows = metricRows,
				type = "blood_pressure",
				value = item.dbp.toDouble(),
				timestampMillis = timestamp,
				source = SOURCE_SYNC,
			)
		}

		for (item in bloodPressureMeasureRows) {
			val timestamp = normalizeTimestamp(item.timestamp)
			if (!isWithinRange(timestamp, startTimeMillis, endTimeMillis)) {
				continue
			}

			addMetricRow(
				metricRows = metricRows,
				type = "blood_pressure",
				value = item.sbp.toDouble(),
				timestampMillis = timestamp,
				source = SOURCE_SYNC,
			)
			addMetricRow(
				metricRows = metricRows,
				type = "blood_pressure",
				value = item.dbp.toDouble(),
				timestampMillis = timestamp,
				source = SOURCE_SYNC,
			)
		}
	}

	private fun collectTemperatureData(
		syncData: FcSyncData,
		startTimeMillis: Long,
		endTimeMillis: Long,
		metricRows: MutableList<Map<String, Any>>,
	) {
		val temperatureRows = mutableListOf<FcTemperatureData>()
		runCatching {
			temperatureRows.addAll(syncData.toTemperature().orEmpty())
		}
		runCatching {
			temperatureRows.addAll(syncData.toTemperatureMeasure().orEmpty())
		}

		for (item in temperatureRows) {
			val timestamp = normalizeTimestamp(item.timestamp)
			if (!isWithinRange(timestamp, startTimeMillis, endTimeMillis)) {
				continue
			}

			val rawValue = when {
				item.body > 0f -> item.body.toDouble()
				item.wrist > 0f -> item.wrist.toDouble()
				else -> null
			} ?: continue

			val value = normalizeTemperatureValue(rawValue) ?: continue

			addMetricRow(
				metricRows = metricRows,
				type = "body_temperature",
				value = value,
				timestampMillis = timestamp,
				source = SOURCE_SYNC,
			)
		}
	}

	private fun collectOxygenData(
		syncData: FcSyncData,
		startTimeMillis: Long,
		endTimeMillis: Long,
		metricRows: MutableList<Map<String, Any>>,
	) {
		val oxygenRows = mutableListOf<FcOxygenData>()
		runCatching {
			oxygenRows.addAll(syncData.toOxygen().orEmpty())
		}
		runCatching {
			oxygenRows.addAll(syncData.toOxygenMeasure().orEmpty())
		}

		for (item in oxygenRows) {
			val timestamp = normalizeTimestamp(item.timestamp)
			if (!isWithinRange(timestamp, startTimeMillis, endTimeMillis)) {
				continue
			}

			val value = normalizeOxygenValue(item.oxygen.toDouble()) ?: continue

			addMetricRow(
				metricRows = metricRows,
				type = "oxygen_saturation",
				value = value,
				timestampMillis = timestamp,
				source = SOURCE_SYNC,
			)
		}
	}

	private fun collectSleepData(
		syncData: FcSyncData,
		startTimeMillis: Long,
		endTimeMillis: Long,
		metricRows: MutableList<Map<String, Any>>,
	) {
		val sleepRows: List<FcSleepData> = runCatching {
			syncData.toSleep().orEmpty()
		}.getOrElse {
			emptyList()
		}

		for (sleepData in sleepRows) {
			val durationMinutes = calculateSleepMinutes(
				sleepData = sleepData,
				startTimeMillis = startTimeMillis,
				endTimeMillis = endTimeMillis,
			)

			if (durationMinutes <= 0.0) {
				continue
			}

			val timestamp = resolveSleepTimestamp(sleepData, endTimeMillis)

			addMetricRow(
				metricRows = metricRows,
				type = "sleep",
				value = durationMinutes,
				timestampMillis = timestamp,
				source = SOURCE_SYNC,
			)
		}
	}

	private fun collectTodayTotalSleepData(
		syncData: FcSyncData,
		startTimeMillis: Long,
		endTimeMillis: Long,
		metricRows: MutableList<Map<String, Any>>,
	) {
		val todayTotal: FcTodayTotalData = runCatching {
			syncData.toTodayTotal()
		}.getOrNull() ?: return

		val deepSleep = todayTotal.deepSleep
		val lightSleep = todayTotal.lightSleep
		val sleepMinutes = (deepSleep + lightSleep).toDouble()
		if (sleepMinutes <= 0.0) {
			return
		}

		var timestamp = normalizeTimestamp(todayTotal.timestamp)
		if (timestamp <= 0L) {
			timestamp = endTimeMillis
		}

		if (!isWithinRange(timestamp, startTimeMillis, endTimeMillis)) {
			timestamp = endTimeMillis
		}

		addMetricRow(
			metricRows = metricRows,
			type = "sleep",
			value = sleepMinutes,
			timestampMillis = timestamp,
			source = SOURCE_SYNC,
		)
	}

	private fun collectTodayTotalData(
		syncData: FcSyncData,
		startTimeMillis: Long,
		endTimeMillis: Long,
		metricRows: MutableList<Map<String, Any>>,
	) {
		val todayTotal: FcTodayTotalData = runCatching {
			syncData.toTodayTotal()
		}.getOrNull() ?: return

		var timestamp = normalizeTimestamp(todayTotal.timestamp)
		if (timestamp <= 0L) {
			timestamp = endTimeMillis
		}

		if (!isWithinRange(timestamp, startTimeMillis, endTimeMillis)) {
			timestamp = endTimeMillis
		}

		if (todayTotal.step > 0) {
			addMetricRow(
				metricRows = metricRows,
				type = "steps",
				value = todayTotal.step.toDouble(),
				timestampMillis = timestamp,
				source = SOURCE_SYNC,
			)
		}

		if (todayTotal.distance > 0) {
			addMetricRow(
				metricRows = metricRows,
				type = "distance",
				value = todayTotal.distance.toDouble(),
				timestampMillis = timestamp,
				source = SOURCE_SYNC,
			)
		}

		if (todayTotal.heartRate > 0) {
			addMetricRow(
				metricRows = metricRows,
				type = "heart_rate",
				value = todayTotal.heartRate.toDouble(),
				timestampMillis = timestamp,
				source = SOURCE_SYNC,
			)
		}
	}

	private fun calculateSleepMinutes(
		sleepData: FcSleepData,
		startTimeMillis: Long,
		endTimeMillis: Long,
	): Double {
		var totalMillis = 0L
		var nonSoberMillis = 0L

		for (item in sleepData.items) {
			val itemStart = normalizeTimestamp(item.startTime)
			val itemEnd = normalizeTimestamp(item.endTime)

			if (itemEnd <= itemStart) {
				continue
			}

			val overlapStart = max(itemStart, startTimeMillis)
			val overlapEnd = min(itemEnd, endTimeMillis)
			if (overlapEnd > overlapStart) {
				val overlapDuration = (overlapEnd - overlapStart)
				totalMillis += overlapDuration
				if (item.status != FcSleepItem.STATUS_SOBER) {
					nonSoberMillis += overlapDuration
				}
			}
		}

		val resolvedMillis = if (nonSoberMillis > 0L) nonSoberMillis else totalMillis
		return resolvedMillis / 60000.0
	}

	private fun normalizeTemperatureValue(rawValue: Double): Double? {
		if (!rawValue.isFinite() || rawValue <= 0.0) {
			return null
		}

		var normalized = rawValue
		while (normalized > 80.0) {
			normalized /= 10.0
		}

		if (normalized < 20.0 || normalized > 45.0) {
			return null
		}

		return normalized
	}

	private fun normalizeOxygenValue(rawValue: Double): Double? {
		if (!rawValue.isFinite() || rawValue <= 0.0) {
			return null
		}

		var normalized = rawValue
		if (normalized > 100.0) {
			normalized = if (normalized <= 1000.0) {
				normalized / 10.0
			} else {
				normalized / 100.0
			}
		}

		if (normalized <= 0.0 || normalized > 100.0) {
			return null
		}

		return normalized
	}

	private fun syncTypeName(type: Int): String {
		return when (type) {
			FcSyncDataType.ERROR -> "ERROR"
			FcSyncDataType.STEP -> "STEP"
			FcSyncDataType.SLEEP -> "SLEEP"
			FcSyncDataType.HEART_RATE -> "HEART_RATE"
			FcSyncDataType.OXYGEN -> "OXYGEN"
			FcSyncDataType.BLOOD_PRESSURE -> "BLOOD_PRESSURE"
			FcSyncDataType.SPORT -> "SPORT"
			FcSyncDataType.ECG -> "ECG"
			FcSyncDataType.TEMPERATURE -> "TEMPERATURE"
			FcSyncDataType.PRESSURE -> "PRESSURE"
			FcSyncDataType.GAME -> "GAME"
			FcSyncDataType.MOOD -> "MOOD"
			FcSyncDataType.GPS -> "GPS"
			FcSyncDataType.HEART_RATE_MEASURE -> "HEART_RATE_MEASURE"
			FcSyncDataType.OXYGEN_MEASURE -> "OXYGEN_MEASURE"
			FcSyncDataType.BLOOD_PRESSURE_MEASURE -> "BLOOD_PRESSURE_MEASURE"
			FcSyncDataType.TEMPERATURE_MEASURE -> "TEMPERATURE_MEASURE"
			FcSyncDataType.PRESSURE_MEASURE -> "PRESSURE_MEASURE"
			FcSyncDataType.HEART_RATE_RESTING -> "HEART_RATE_RESTING"
			FcSyncDataType.TODAY_TOTAL_DATA -> "TODAY_TOTAL_DATA"
			else -> "UNKNOWN"
		}
	}

	private fun hasMetricRow(metricRows: List<Map<String, Any>>, type: String): Boolean {
		return metricRows.any { row ->
			if (row["type"] != type) {
				return@any false
			}

			val value = (row["value"] as? Number)?.toDouble() ?: return@any false
			value > 0.0
		}
	}

	private fun resolveSleepTimestamp(sleepData: FcSleepData, endTimeMillis: Long): Long {
		val latestItemEnd = sleepData.items
			.asSequence()
			.map { item -> normalizeTimestamp(item.endTime) }
			.filter { itemEnd -> itemEnd > 0L }
			.maxOrNull()

		val resolved = latestItemEnd ?: normalizeTimestamp(sleepData.timestamp)
		return min(resolved, endTimeMillis)
	}

	private fun normalizeTimestamp(rawTimestamp: Long): Long {
		if (rawTimestamp <= 0L) {
			return rawTimestamp
		}
		return if (rawTimestamp < 100_000_000_000L) {
			rawTimestamp * 1000L
		} else {
			rawTimestamp
		}
	}

	private fun isWithinRange(
		timestampMillis: Long,
		startTimeMillis: Long,
		endTimeMillis: Long,
	): Boolean {
		return timestampMillis in startTimeMillis..endTimeMillis
	}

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
