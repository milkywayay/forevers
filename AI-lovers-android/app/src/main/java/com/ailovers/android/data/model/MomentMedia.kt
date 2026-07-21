package com.ailovers.android.data.model

sealed class MomentMediaSlide(val id: String) {
    data class Video(val url: String, val thumbnail: String?) : MomentMediaSlide(url)
    data class Image(val url: String) : MomentMediaSlide(url)
    data class Gif(val url: String) : MomentMediaSlide(url)

    val isVideo: Boolean
        get() = this is Video
}

fun Moment.feedMediaSlides(): List<MomentMediaSlide> {
    val slides = mutableListOf<MomentMediaSlide>()
    if (!video_url.isNullOrBlank()) {
        slides += MomentMediaSlide.Video(video_url, video_thumbnail)
    }
    images.orEmpty().filter { it.isNotBlank() }.forEach { url ->
        slides += if (isGifUrl(url)) {
            MomentMediaSlide.Gif(url)
        } else {
            MomentMediaSlide.Image(url)
        }
    }
    return slides
}

fun Moment.hasFeedMedia(): Boolean = feedMediaSlides().isNotEmpty()

private fun isGifUrl(url: String): Boolean {
    val lower = url.lowercase()
    return lower.endsWith(".gif") || lower.contains(".gif?")
}
