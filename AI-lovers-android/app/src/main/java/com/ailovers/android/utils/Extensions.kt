package com.ailovers.android.utils

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.text.format.DateUtils
import android.view.View
import android.widget.ImageView
import android.widget.Toast
import androidx.fragment.app.Fragment
import com.bumptech.glide.Glide
import com.bumptech.glide.load.resource.bitmap.CenterCrop
import com.bumptech.glide.load.resource.bitmap.RoundedCorners
import com.bumptech.glide.request.RequestOptions
import com.google.android.material.snackbar.Snackbar
import java.io.File
import java.io.FileOutputStream
import java.text.SimpleDateFormat
import java.util.*

/**
 * 扩展函数集合
 */

/**
 * 显示Toast消息
 */
fun Context.showToast(message: String, duration: Int = Toast.LENGTH_SHORT) {
    Toast.makeText(this, message, duration).show()
}

/**
 * 显示Snackbar消息
 */
fun View.showSnackbar(message: String, duration: Int = Snackbar.LENGTH_SHORT) {
    Snackbar.make(this, message, duration).show()
}

/**
 * Fragment显示Toast消息
 */
fun Fragment.showToast(message: String, duration: Int = Toast.LENGTH_SHORT) {
    context?.showToast(message, duration)
}

/**
 * 使用Glide加载图片
 */
fun ImageView.loadImage(url: String?, placeholder: Int? = null, errorPlaceholder: Int? = null) {
    if (url.isNullOrEmpty()) {
        placeholder?.let { setImageResource(it) }
        return
    }
    
    val requestOptions = RequestOptions()
    placeholder?.let { requestOptions.placeholder(it) }
    errorPlaceholder?.let { requestOptions.error(it) }
    
    Glide.with(context)
        .load(url)
        .apply(requestOptions)
        .into(this)
}

/**
 * 使用Glide加载圆角图片
 */
fun ImageView.loadRoundedImage(url: String?, cornerRadius: Int, placeholder: Int? = null, errorPlaceholder: Int? = null) {
    if (url.isNullOrEmpty()) {
        placeholder?.let { setImageResource(it) }
        return
    }
    
    val requestOptions = RequestOptions()
        .transform(CenterCrop(), RoundedCorners(cornerRadius))
    placeholder?.let { requestOptions.placeholder(it) }
    errorPlaceholder?.let { requestOptions.error(it) }
    
    Glide.with(context)
        .load(url)
        .apply(requestOptions)
        .into(this)
}

/**
 * 使用Glide加载圆形图片
 */
fun ImageView.loadCircleImage(url: String?, placeholder: Int? = null, errorPlaceholder: Int? = null) {
    if (url.isNullOrEmpty()) {
        placeholder?.let { setImageResource(it) }
        return
    }
    
    val requestOptions = RequestOptions().circleCrop()
    placeholder?.let { requestOptions.placeholder(it) }
    errorPlaceholder?.let { requestOptions.error(it) }
    
    Glide.with(context)
        .load(url)
        .apply(requestOptions)
        .into(this)
}

/**
 * 格式化日期时间
 */
fun String.formatDateTime(pattern: String = "yyyy-MM-dd HH:mm:ss"): String {
    return try {
        val inputFormat = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.getDefault())
        inputFormat.timeZone = TimeZone.getTimeZone("UTC")
        val date = inputFormat.parse(this)
        
        val outputFormat = SimpleDateFormat(pattern, Locale.getDefault())
        outputFormat.timeZone = TimeZone.getDefault()
        date?.let { outputFormat.format(it) } ?: ""
    } catch (e: Exception) {
        this
    }
}

/**
 * 获取相对时间（例如：刚刚、5分钟前、昨天等）
 */
fun String.getRelativeTimeSpan(): CharSequence {
    return try {
        val inputFormat = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.getDefault())
        inputFormat.timeZone = TimeZone.getTimeZone("UTC")
        val date = inputFormat.parse(this)
        
        date?.let {
            val now = System.currentTimeMillis()
            DateUtils.getRelativeTimeSpanString(it.time, now, DateUtils.MINUTE_IN_MILLIS)
        } ?: ""
    } catch (e: Exception) {
        this
    }
}

/**
 * 压缩图片
 */
fun Context.compressImage(uri: Uri, maxWidth: Int = 1024, maxHeight: Int = 1024, quality: Int = 80): File? {
    return try {
        val inputStream = contentResolver.openInputStream(uri) ?: return null
        val options = BitmapFactory.Options().apply {
            inJustDecodeBounds = true
        }
        BitmapFactory.decodeStream(inputStream, null, options)
        inputStream.close()
        
        var width = options.outWidth
        var height = options.outHeight
        var inSampleSize = 1
        
        if (width > maxWidth || height > maxHeight) {
            val widthRatio = Math.ceil(width.toDouble() / maxWidth.toDouble()).toInt()
            val heightRatio = Math.ceil(height.toDouble() / maxHeight.toDouble()).toInt()
            inSampleSize = Math.max(widthRatio, heightRatio)
        }
        
        val newOptions = BitmapFactory.Options().apply {
            this.inSampleSize = inSampleSize
        }
        
        val newInputStream = contentResolver.openInputStream(uri) ?: return null
        val bitmap = BitmapFactory.decodeStream(newInputStream, null, newOptions)
        newInputStream.close()
        
        val outputFile = File(cacheDir, "compressed_${System.currentTimeMillis()}.jpg")
        val outputStream = FileOutputStream(outputFile)
        bitmap?.compress(Bitmap.CompressFormat.JPEG, quality, outputStream)
        outputStream.close()
        
        outputFile
    } catch (e: Exception) {
        e.printStackTrace()
        null
    }
}

/**
 * 获取文件大小的可读字符串
 */
fun Long.getReadableFileSize(): String {
    if (this <= 0) return "0 B"
    val units = arrayOf("B", "KB", "MB", "GB", "TB")
    val digitGroups = (Math.log10(this.toDouble()) / Math.log10(1024.0)).toInt()
    return String.format("%.1f %s", this / Math.pow(1024.0, digitGroups.toDouble()), units[digitGroups])
}