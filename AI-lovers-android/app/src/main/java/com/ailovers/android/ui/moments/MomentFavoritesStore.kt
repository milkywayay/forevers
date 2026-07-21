package com.ailovers.android.ui.moments

import com.ailovers.android.data.local.PreferenceManager

object MomentFavoritesStore {
    private fun key(userId: Int): String = "favorite_moments_$userId"

    fun isFavorited(momentId: Int, userId: Int): Boolean {
        return favorites(userId).contains(momentId)
    }

    fun toggle(momentId: Int, userId: Int) {
        val mutable = favorites(userId).toMutableSet()
        if (mutable.contains(momentId)) {
            mutable.remove(momentId)
        } else {
            mutable.add(momentId)
        }
        PreferenceManager.putStringSet(key(userId), mutable.map { it.toString() }.toSet())
    }

    private fun favorites(userId: Int): Set<Int> {
        return PreferenceManager.getStringSet(key(userId)).mapNotNull { it.toIntOrNull() }.toSet()
    }
}
