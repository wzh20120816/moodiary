package cn.yooss.moodiary_native

import android.app.Activity
import android.app.Application
import android.content.Context
import android.content.pm.PackageManager
import android.os.Bundle
import android.os.SystemClock
import android.view.MotionEvent
import android.view.View
import android.widget.FrameLayout
import com.amap.api.maps.AMap
import com.amap.api.maps.AMapOptions
import com.amap.api.maps.CameraUpdateFactory
import com.amap.api.maps.MapsInitializer
import com.amap.api.maps.TextureMapView
import com.amap.api.maps.model.CameraPosition
import com.amap.api.maps.model.CircleOptions
import com.amap.api.maps.model.LatLng
import com.amap.api.maps.model.PolylineOptions
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

private object AmapPrivacy {
    private var configured = false

    fun ensure(context: Context) {
        if (configured) return
        synchronized(this) {
            if (configured) return
            MapsInitializer.updatePrivacyShow(context.applicationContext, true, true)
            MapsInitializer.updatePrivacyAgree(context.applicationContext, true)
            configured = true
        }
    }
}

internal class AmapViewFactory(private val sdk: AmapSdk) :
    PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView =
        sdk.createPlatformView(context, viewId, args)
}

internal class AmapSdk(
    private val app: Application,
    private val messenger: BinaryMessenger,
) : AmapSdkApi, Application.ActivityLifecycleCallbacks {
    private val views = mutableMapOf<Long, AmapPlatformView>()
    private var activity: Activity? = null
    private var resumed = false

    init {
        app.registerActivityLifecycleCallbacks(this)
    }

    val isResumed: Boolean get() = resumed

    fun attachActivity(next: Activity?) {
        activity = next
        if (next == null) {
            resumed = false
            views.values.toList().forEach { it.pause() }
        } else {
            // Flutter creates platform views after the first frame, so a newly
            // attached activity is on its way to resumed.
            resumed = true
            views.values.toList().forEach { it.resume() }
        }
    }

    fun register(viewId: Long, view: AmapPlatformView) {
        views[viewId] = view
    }

    fun unregister(viewId: Long) {
        views.remove(viewId)
    }

    fun createPlatformView(context: Context, viewId: Int, args: Any?): PlatformView {
        val params = args as? Map<*, *> ?: emptyMap<String, Any?>()
        return AmapPlatformView(context, viewId, messenger, this, params)
    }

    fun dispose() {
        app.unregisterActivityLifecycleCallbacks(this)
        views.values.toList().forEach { it.close() }
        views.clear()
        activity = null
        resumed = false
    }

    override fun isConfigured(): Boolean = try {
        val info = app.packageManager.getApplicationInfo(
            app.packageName,
            PackageManager.GET_META_DATA,
        )
        val key = info.metaData?.getString("com.amap.api.v2.apikey")
        !key.isNullOrBlank()
    } catch (_: Exception) {
        false
    }

    override fun setMarkers(
        viewId: Long,
        markers: List<AmapMarkerPoint>,
    ): List<AmapMarkerPosition> = views[viewId]?.setMarkers(markers) ?: emptyList()

    override fun setOverlays(
        viewId: Long,
        circles: List<AmapCircle>,
        polylines: List<AmapPolyline>,
    ) {
        views[viewId]?.setOverlays(circles, polylines)
    }

    override fun moveCamera(
        viewId: Long,
        latitude: Double,
        longitude: Double,
        zoom: Double,
    ) {
        views[viewId]?.moveCamera(latitude, longitude, zoom, 0L)
    }

    override fun animateCamera(
        viewId: Long,
        latitude: Double,
        longitude: Double,
        zoom: Double,
        durationMillis: Long,
    ) {
        views[viewId]?.moveCamera(latitude, longitude, zoom, durationMillis)
    }

    override fun setInteractive(viewId: Long, interactive: Boolean) {
        views[viewId]?.setInteractive(interactive)
    }

    override fun setDarkMode(viewId: Long, dark: Boolean) {
        views[viewId]?.setDarkMode(dark)
    }

    override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) = Unit

    override fun onActivityStarted(activity: Activity) = Unit

    override fun onActivityResumed(activity: Activity) {
        if (activity !== this.activity) return
        resumed = true
        views.values.toList().forEach { it.resume() }
    }

    override fun onActivityPaused(activity: Activity) {
        if (activity !== this.activity) return
        resumed = false
        views.values.toList().forEach { it.pause() }
    }

    override fun onActivityStopped(activity: Activity) = Unit

    override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) = Unit

    override fun onActivityDestroyed(activity: Activity) = Unit
}

internal class AmapPlatformView(
    private val context: Context,
    private val viewId: Int,
    messenger: BinaryMessenger,
    private val sdk: AmapSdk,
    params: Map<*, *>,
) : PlatformView {
    private data class MarkerPoint(val id: String, val point: LatLng)

    private val density = context.resources.displayMetrics.density
    private val events = AmapMapEvents(messenger, "amap$viewId")
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val fallback = FrameLayout(context)
    private var contentView: View = fallback
    private var mapView: TextureMapView? = null
    private var map: AMap? = null
    private var markers = emptyList<MarkerPoint>()
    private var dartStarted = false
    private var mapLoaded = false
    private var readySent = false
    private var closed = false
    private var resumed = false
    private var touching = false
    private var flingUntil = 0L

    private val privacyAccepted = params["privacyAccepted"] as? Boolean ?: false
    private val initialLatitude = (params["lat"] as? Number)?.toDouble() ?: 35.0
    private val initialLongitude = (params["lng"] as? Number)?.toDouble() ?: 105.0
    private val initialZoom = (params["zoom"] as? Number)?.toDouble() ?: 3.0
    private val initialDark = params["dark"] as? Boolean ?: false
    private val initialInteractive = params["interactive"] as? Boolean ?: true

    init {
        sdk.register(viewId.toLong(), this)
        if (privacyAccepted && sdk.isConfigured()) {
            AmapPrivacy.ensure(context)
            val options = AMapOptions()
                .logoPosition(AMapOptions.LOGO_POSITION_BOTTOM_RIGHT)
                .mapType(if (initialDark) AMap.MAP_TYPE_NIGHT else AMap.MAP_TYPE_NORMAL)
            val view = TextureMapView(context, options)
            view.onCreate(null)
            mapView = view
            contentView = view
            val amap = view.map
            map = amap
            amap.moveCamera(
                CameraUpdateFactory.newLatLngZoom(
                    LatLng(initialLatitude, initialLongitude),
                    initialZoom.toFloat(),
                ),
            )
            amap.setMyLocationEnabled(false)
            applyInteractive(amap, initialInteractive)
            amap.setOnMapLoadedListener {
                mapLoaded = true
                if (dartStarted) {
                    if (readySent) emitCamera() else maybeNotifyReady()
                }
            }
            amap.setOnCameraChangeListener(object : AMap.OnCameraChangeListener {
                override fun onCameraChange(position: CameraPosition?) {
                    emitCamera()
                }

                override fun onCameraChangeFinish(position: CameraPosition?) {
                    emitCamera()
                }
            })
            amap.setOnMapTouchListener(object : AMap.OnMapTouchListener {
                override fun onTouch(event: MotionEvent?) {
                    event ?: return
                    when (event.actionMasked) {
                        MotionEvent.ACTION_DOWN,
                        MotionEvent.ACTION_MOVE -> touching = true
                        MotionEvent.ACTION_UP,
                        MotionEvent.ACTION_CANCEL -> {
                            touching = false
                            flingUntil = SystemClock.uptimeMillis() + 1_000L
                        }
                    }
                }
            })
            if (sdk.isResumed) resume()
        }
    }

    override fun getView(): View = contentView

    override fun dispose() {
        close()
    }

    fun setMarkers(markers: List<AmapMarkerPoint>): List<AmapMarkerPosition> {
        if (closed) return emptyList()
        this.markers = markers.map {
            MarkerPoint(it.id, LatLng(it.latitude, it.longitude))
        }
        dartStarted = true
        maybeNotifyReady()
        return projectMarkers()
    }

    fun setOverlays(circles: List<AmapCircle>, polylines: List<AmapPolyline>) {
        val amap = map ?: return
        if (closed) return
        amap.clear()
        for (circle in circles) {
            amap.addCircle(
                CircleOptions()
                    .center(LatLng(circle.latitude, circle.longitude))
                    .radius(circle.radius)
                    .fillColor(circle.fillColor.toInt())
                    .strokeColor(circle.strokeColor.toInt())
                    .strokeWidth(circle.strokeWidth.toFloat())
                    .visible(true),
            )
        }
        for (line in polylines) {
            val options = PolylineOptions()
                .color(line.color.toInt())
                .width(line.width.toFloat())
            for (point in line.points) {
                options.add(LatLng(point.latitude, point.longitude))
            }
            amap.addPolyline(options)
        }
    }

    fun moveCamera(latitude: Double, longitude: Double, zoom: Double, durationMillis: Long) {
        val amap = map ?: return
        if (closed) return
        touching = false
        flingUntil = 0L
        val update = CameraUpdateFactory.newLatLngZoom(
            LatLng(latitude, longitude),
            zoom.toFloat(),
        )
        if (durationMillis > 0) {
            amap.animateCamera(update, durationMillis, null)
        } else {
            amap.moveCamera(update)
        }
    }

    fun setInteractive(interactive: Boolean) {
        val amap = map ?: return
        if (closed) return
        applyInteractive(amap, interactive)
    }

    fun setDarkMode(dark: Boolean) {
        val amap = map ?: return
        if (closed) return
        amap.mapType = if (dark) AMap.MAP_TYPE_NIGHT else AMap.MAP_TYPE_NORMAL
    }

    fun resume() {
        if (closed || resumed) return
        resumed = true
        mapView?.onResume()
    }

    fun pause() {
        if (closed || !resumed) return
        resumed = false
        mapView?.onPause()
    }

    fun close() {
        if (closed) return
        closed = true
        sdk.unregister(viewId.toLong())
        scope.cancel()
        mapView?.onDestroy()
        mapView = null
        map = null
    }

    private fun applyInteractive(amap: AMap, interactive: Boolean) {
        val ui = amap.uiSettings
        ui.setZoomControlsEnabled(false)
        ui.setScaleControlsEnabled(false)
        ui.setCompassEnabled(false)
        ui.setMyLocationButtonEnabled(false)
        ui.setAllGesturesEnabled(interactive)
        ui.setScrollGesturesEnabled(interactive)
        ui.setZoomGesturesEnabled(interactive)
        ui.setRotateGesturesEnabled(false)
        ui.setTiltGesturesEnabled(false)
    }

    private fun maybeNotifyReady() {
        if (closed || readySent || !dartStarted) return
        readySent = true
        scope.launch {
            try {
                events.onMapReady()
            } catch (_: Exception) {
            }
            try {
                emitCameraInternal()
            } catch (_: Exception) {
            }
        }
    }

    private fun emitCamera() {
        if (closed || !dartStarted) return
        scope.launch {
            try {
                emitCameraInternal()
            } catch (_: Exception) {
            }
        }
    }

    private suspend fun emitCameraInternal() {
        if (closed) return
        val amap = map ?: return
        val position = amap.cameraPosition ?: return
        val now = SystemClock.uptimeMillis()
        val camera = AmapCamera(
            position.target.latitude,
            position.target.longitude,
            position.zoom.toDouble(),
            touching || now < flingUntil,
            projectMarkers(),
        )
        events.onCameraChange(camera)
    }

    private fun projectMarkers(): List<AmapMarkerPosition> {
        val amap = map ?: return emptyList()
        if (!mapLoaded) return emptyList()
        return markers.mapNotNull { marker ->
            try {
                val point = amap.projection.toScreenLocation(marker.point) ?: return@mapNotNull null
                AmapMarkerPosition(
                    marker.id,
                    point.x / density.toDouble(),
                    point.y / density.toDouble(),
                )
            } catch (_: Exception) {
                null
            }
        }
    }
}
