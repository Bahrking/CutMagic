
========== .github/workflows/apk.yml ==========
name: Build APK
on: [push, workflow_dispatch]
jobs:
  apk:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with: { distribution: temurin, java-version: 17 }
      - uses: gradle/actions/setup-gradle@v4
        with: { gradle-version: "8.9" }
      - run: gradle assembleDebug
      - uses: actions/upload-artifact@v4
        with: { name: apk, path: app/build/outputs/apk/debug/*.apk }

========== app/build.gradle.kts ==========
plugins { id("com.android.application"); id("org.jetbrains.kotlin.android"); id("org.jetbrains.kotlin.plugin.compose") }
android {
  namespace = "com.bgpro"; compileSdk = 34
  defaultConfig { applicationId = "com.bgpro"; minSdk = 29; targetSdk = 34; versionCode = 1; versionName = "1.0" }
  compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
  kotlinOptions { jvmTarget = "17" }
  buildFeatures { compose = true }
}
dependencies {
  implementation(platform("androidx.compose:compose-bom:2024.09.00"))
  implementation("androidx.compose.material3:material3")
  implementation("androidx.compose.material:material-icons-core")
  implementation("androidx.activity:activity-compose:1.9.2")
  implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.8.5")
  implementation("com.google.android.gms:play-services-mlkit-subject-segmentation:16.0.0-beta1")
}

========== app/src/main/AndroidManifest.xml ==========
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
  <application android:label="BG Remover Pro" android:supportsRtl="true" android:theme="@style/App">
    <meta-data android:name="com.google.mlkit.vision.DEPENDENCIES" android:value="subject_segment"/>
    <activity android:name=".MainActivity" android:exported="true">
      <intent-filter><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LAUNCHER"/></intent-filter>
    </activity>
  </application>
</manifest>

========== app/src/main/java/com/bgpro/MainActivity.kt ==========
package com.bgpro
import android.os.Bundle
import androidx.activity.*
import androidx.activity.compose.*
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.grid.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.*
import androidx.lifecycle.viewmodel.compose.viewModel
import com.bgpro.ui.*

class MainActivity : ComponentActivity() {
  override fun onCreate(s: Bundle?) {
    super.onCreate(s)
    setContent {
      MaterialTheme(darkColorScheme(primary = Color(0xFF9D6BFF), onPrimary = Color.White, background = Color(0xFF08070C), surface = Color(0xFF08070C), secondaryContainer = Color(0xFF35225E))) {
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) { App() }
      }
    }
  }
}

@Composable fun App(vm: EditorViewModel = viewModel()) {
  var tab by androidx.compose.runtime.saveable.rememberSaveable { mutableIntStateOf(0) }
  val picker = rememberLauncherForActivityResult(PickVisualMedia()) { it?.let { u -> vm.open(u); tab = 1 } }
  val pick = { picker.launch(PickVisualMediaRequest(PickVisualMedia.ImageOnly)) }
  Scaffold(bottomBar = {
    NavigationBar {
      listOf("الرئيسية" to Icons.Filled.Home, "المحرر" to Icons.Filled.Edit, "مشاريعي" to Icons.Filled.List).forEachIndexed { i, (n, icon) ->
        NavigationBarItem(tab == i, { tab = i }, { Icon(icon, null) }, label = { Text(n) })
      }
    }
  }) { pad ->
    Box(Modifier.padding(pad).fillMaxSize()) {
      when (tab) {
        0 -> Column(Modifier.padding(24.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
          Text("BG REMOVER PRO", style = MaterialTheme.typography.headlineLarge, color = MaterialTheme.colorScheme.primary)
          Text("أزل خلفية صورتك، صحّح الحواف، واحفظها PNG شفافًا.")
          Button({ pick() }, Modifier.fillMaxWidth().height(56.dp)) { Text("اختر صورة") }
        }
        1 -> Editor(vm) { pick() }
        else -> {
          val list = remember { vm.projects() }
          if (list.isEmpty()) Text("لا توجد صور محفوظة بعد.", Modifier.padding(24.dp))
          LazyVerticalGrid(GridCells.Adaptive(110.dp)) {
            items(list) { u -> Image(remember(u) { vm.thumbnail(u).asImageBitmap() }, null, Modifier.padding(4.dp).aspectRatio(1f)) }
          }
        }
      }
    }
  }
}

========== app/src/main/java/com/bgpro/data/Images.kt ==========
package com.bgpro.data
import android.content.*
import android.graphics.*
import android.net.Uri
import android.provider.MediaStore

class Images(private val ctx: Context) {
  private val store = MediaStore.Images.Media.EXTERNAL_CONTENT_URI
  fun load(uri: Uri): Bitmap = ImageDecoder.decodeBitmap(ImageDecoder.createSource(ctx.contentResolver, uri)) { d, info, _ ->
    d.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
    val k = minOf(1f, 2048f / maxOf(info.size.width, info.size.height))
    d.setTargetSize((info.size.width * k).toInt(), (info.size.height * k).toInt())
  }
  fun savePng(b: Bitmap) {
    val v = ContentValues().apply {
      put(MediaStore.MediaColumns.DISPLAY_NAME, "cutout_${System.currentTimeMillis()}.png")
      put(MediaStore.MediaColumns.MIME_TYPE, "image/png")
      put(MediaStore.MediaColumns.RELATIVE_PATH, "Pictures/BGRemoverPro")
    }
    val uri = ctx.contentResolver.insert(store, v)!!
    ctx.contentResolver.openOutputStream(uri)!!.use { check(b.compress(Bitmap.CompressFormat.PNG, 100, it)) }
  }
  fun projects(): List<Uri> = buildList {
    ctx.contentResolver.query(store, arrayOf(MediaStore.MediaColumns._ID), "${MediaStore.MediaColumns.RELATIVE_PATH} LIKE ?",
      arrayOf("Pictures/BGRemoverPro%"), "${MediaStore.MediaColumns.DATE_ADDED} DESC")?.use {
      while (it.moveToNext()) add(ContentUris.withAppendedId(store, it.getLong(0)))
    }
  }
}

========== app/src/main/java/com/bgpro/processing/Cutout.kt ==========
package com.bgpro.processing
import android.graphics.*
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.segmentation.subject.*

object Cutout {
  fun segment(src: Bitmap, done: (Bitmap) -> Unit, fail: (Exception) -> Unit) {
    val client = SubjectSegmentation.getClient(SubjectSegmenterOptions.Builder().enableForegroundConfidenceMask().build())
    client.process(InputImage.fromBitmap(src, 0)).addOnSuccessListener { r ->
      val f = r.foregroundConfidenceMask!!
      val px = IntArray(src.width * src.height) {
        // إزالة الهالات: قص الثقة الضعيفة ثم تنعيم الحافة
        val t = ((f.get(it) - .2f) / .65f).coerceIn(0f, 1f)
        (t * t * (3 - 2 * t) * 255).toInt() shl 24
      }
      val m = Bitmap.createBitmap(src.width, src.height, Bitmap.Config.ALPHA_8)
      m.setPixels(px, 0, src.width, 0, 0, src.width, src.height)
      done(m)
    }.addOnFailureListener(fail).addOnCompleteListener { client.close() }
  }
  fun draw(c: Canvas, src: Bitmap, mask: Bitmap) {
    val n = c.saveLayer(0f, 0f, src.width.toFloat(), src.height.toFloat(), null)
    c.drawBitmap(src, 0f, 0f, null)
    c.drawBitmap(mask, 0f, 0f, Paint().apply { xfermode = PorterDuffXfermode(PorterDuff.Mode.DST_IN) })
    c.restoreToCount(n)
  }
  fun brush(width: Float, soft: Float, erase: Boolean) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
    style = Paint.Style.STROKE; strokeCap = Paint.Cap.ROUND; strokeWidth = width * (1 - soft / 2); color = Color.BLACK
    if (soft > 0) maskFilter = BlurMaskFilter(width * soft / 3, BlurMaskFilter.Blur.NORMAL)
    if (erase) xfermode = PorterDuffXfermode(PorterDuff.Mode.DST_OUT)
  }
}

========== app/src/main/java/com/bgpro/ui/Editor.kt ==========
package com.bgpro.ui
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.*
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.Alignment
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.input.pointer.*
import androidx.compose.ui.unit.dp
import com.bgpro.processing.Cutout

@Composable fun Editor(vm: EditorViewModel, pick: () -> Unit) {
  val src = vm.source
  var erase by remember { mutableStateOf(true) }
  var size by remember { mutableFloatStateOf(60f) }
  var soft by remember { mutableFloatStateOf(.3f) }
  var zoom by remember(src) { mutableFloatStateOf(1f) }
  var pan by remember(src) { mutableStateOf(Offset.Zero) }
  Column(Modifier.fillMaxSize().padding(12.dp), horizontalAlignment = Alignment.CenterHorizontally) {
    if (src == null) { Button(pick) { Text("اختر صورة") }; Text(vm.message); return@Column }
    fun fit(w: Float, h: Float) = minOf(w / src.width, h / src.height) * zoom
    fun origin(w: Float, h: Float) = Offset(w / 2 - src.width * fit(w, h) / 2, h / 2 - src.height * fit(w, h) / 2) + pan
    Canvas(Modifier.weight(1f).fillMaxWidth().clipToBounds().background(Color(0xFF1B1726)).pointerInput(src, vm.busy) {
      if (!vm.busy) awaitEachGesture {
        val down = awaitFirstDown()
        var last = down.position; var painting = false; var multi = false
        fun paint(p: Offset) {
          val w = this@pointerInput.size.width.toFloat(); val h = this@pointerInput.size.height.toFloat()
          val k = fit(w, h); val o = origin(w, h)
          if (!painting) { vm.snapshot(); painting = true }
          vm.stroke((last - o) / k, (p - o) / k, size / k, soft, erase); last = p
        }
        do {
          val e = awaitPointerEvent()
          if (e.changes.count { it.pressed } > 1) {
            if (painting) { vm.undo(); painting = false }
            multi = true
            val old = zoom
            zoom = (zoom * e.calculateZoom()).coerceIn(1f, 8f)
            val center = Offset(this@pointerInput.size.width / 2f, this@pointerInput.size.height / 2f)
            val c = e.calculateCentroid(useCurrent = false) - center
            pan = c - (c - pan) * (zoom / old) + e.calculatePan()
          } else if (!multi) e.changes.firstOrNull { it.pressed && it.positionChanged() }?.let { paint(it.position) }
          e.changes.forEach { it.consume() }
        } while (e.changes.any { it.pressed })
      }
    }) {
      vm.version
      val k = fit(this.size.width, this.size.height); val o = origin(this.size.width, this.size.height)
      drawIntoCanvas {
        val c = it.nativeCanvas
        c.save(); c.translate(o.x, o.y); c.scale(k, k)
        vm.background?.let { bg -> c.drawRect(0f, 0f, src.width.toFloat(), src.height.toFloat(), android.graphics.Paint().apply { color = bg }) }
        Cutout.draw(c, src, vm.mask!!); c.restore()
      }
    }
    if (vm.busy) LinearProgressIndicator(Modifier.fillMaxWidth())
    if (vm.message.isNotEmpty()) Text(vm.message)
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
      Button(vm::removeBackground, enabled = !vm.busy) { Text("قص ذكي") }
      FilterChip(erase, { erase = true }, { Text("مسح") })
      FilterChip(!erase, { erase = false }, { Text("استعادة") })
    }
    Text("حجم الفرشاة ${size.toInt()}"); Slider(size, { size = it }, valueRange = 5f..200f)
    Text("نعومة الحواف ${(soft * 100).toInt()}%"); Slider(soft, { soft = it })
    Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
      TextButton(vm::undo, enabled = vm.canUndo && !vm.busy) { Text("تراجع") }
      TextButton(vm::redo, enabled = vm.canRedo && !vm.busy) { Text("إعادة") }
      TextButton({ zoom = 1f; pan = Offset.Zero }) { Text("${(zoom * 100).toInt()}%") }
      TextButton(pick, enabled = !vm.busy) { Text("صورة أخرى") }
    }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
      listOf(null to "شفاف", 0xFFFFFFFF.toInt() to "أبيض", 0xFF000000.toInt() to "أسود", 0xFF7C4DFF.toInt() to "بنفسجي").forEach { (v, n) ->
        FilterChip(vm.background == v, { vm.background = v }, { Text(n) })
      }
    }
    Button(vm::export, Modifier.fillMaxWidth(), enabled = !vm.busy) { Text("حفظ PNG") }
  }
}

========== app/src/main/java/com/bgpro/ui/EditorViewModel.kt ==========
package com.bgpro.ui
import android.app.Application
import android.graphics.*
import android.net.Uri
import androidx.compose.runtime.*
import androidx.lifecycle.*
import com.bgpro.data.Images
import com.bgpro.processing.Cutout
import kotlinx.coroutines.*

class EditorViewModel(app: Application) : AndroidViewModel(app) {
  private val images = Images(app)
  var source by mutableStateOf<Bitmap?>(null); private set
  var mask: Bitmap? = null; private set
  var version by mutableIntStateOf(0); private set
  var busy by mutableStateOf(false); private set
  var message by mutableStateOf("")
  var background by mutableStateOf<Int?>(null)
  private val undo = mutableStateListOf<Bitmap>()
  private val redo = mutableStateListOf<Bitmap>()
  val canUndo get() = undo.isNotEmpty()
  val canRedo get() = redo.isNotEmpty()

  private fun task(block: suspend () -> Unit) = viewModelScope.launch {
    busy = true
    try { block() } catch (e: Exception) { message = "تعذّر التنفيذ: ${e.message}" }
    busy = false
  }
  fun open(uri: Uri) = task {
    val b = withContext(Dispatchers.IO) { images.load(uri) }
    mask = Bitmap.createBitmap(b.width, b.height, Bitmap.Config.ALPHA_8).apply { eraseColor(Color.BLACK) }
    source = b; undo.clear(); redo.clear(); message = ""; version++
  }
  fun removeBackground() {
    val s = source ?: return
    busy = true; message = ""
    Cutout.segment(s, { m -> if (source === s) { snapshot(); mask = m; version++ }; busy = false },
      { busy = false; message = "فشل القص. تأكد من الاتصال لتنزيل النموذج ثم أعد المحاولة." })
  }
  private fun copy() = mask!!.copy(Bitmap.Config.ALPHA_8, true)
  fun snapshot() { undo.add(copy()); if (undo.size > 12) undo.removeAt(0); redo.clear() }
  fun stroke(a: androidx.compose.ui.geometry.Offset, b: androidx.compose.ui.geometry.Offset, width: Float, soft: Float, erase: Boolean) {
    Canvas(mask!!).drawLine(a.x, a.y, b.x, b.y, Cutout.brush(width, soft, erase)); version++
  }
  fun undo() { if (canUndo) { redo.add(copy()); mask = undo.removeAt(undo.lastIndex); version++ } }
  fun redo() { if (canRedo) { undo.add(copy()); mask = redo.removeAt(redo.lastIndex); version++ } }
  fun export() {
    val s = source ?: return
    val m = copy(); val bg = background
    task {
      withContext(Dispatchers.IO) {
        val out = Bitmap.createBitmap(s.width, s.height, Bitmap.Config.ARGB_8888)
        val c = Canvas(out); bg?.let { c.drawColor(it) }; Cutout.draw(c, s, m); images.savePng(out)
      }
      message = "حُفظت الصورة في Pictures/BGRemoverPro"
    }
  }
  fun projects() = images.projects()
  fun thumbnail(u: Uri): Bitmap = getApplication<Application>().contentResolver.loadThumbnail(u, android.util.Size(300, 300), null)
}

========== app/src/main/res/values/styles.xml ==========
<resources><style name="App" parent="android:Theme.Material.NoActionBar"/></resources>

========== build.gradle.kts ==========
plugins {
  id("com.android.application") version "8.5.2" apply false
  id("org.jetbrains.kotlin.android") version "2.0.20" apply false
  id("org.jetbrains.kotlin.plugin.compose") version "2.0.20" apply false
}

========== gradle.properties ==========
android.useAndroidX=true
org.gradle.jvmargs=-Xmx2g

========== settings.gradle.kts ==========
pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
dependencyResolutionManagement { repositories { google(); mavenCentral() } }
include(":app")
