package com.ailovers.android.data.local

import android.content.Context
import android.content.SharedPreferences
import com.ailovers.android.AILoversApp
import com.ailovers.android.utils.Constants

/**
 * SharedPreferences管理类，用于存储和获取本地数据
 */
object PreferenceManager {
    private const val PREF_NAME = "ai_lovers_prefs"
    
    private val prefs: SharedPreferences by lazy {
        AILoversApp.instance.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
    }
    
    /**
     * 存储字符串
     */
    fun putString(key: String, value: String) {
        prefs.edit().putString(key, value).apply()
    }
    
    /**
     * 获取字符串
     */
    fun getString(key: String, defaultValue: String = ""): String {
        return prefs.getString(key, defaultValue) ?: defaultValue
    }
    
    /**
     * 存储布尔值
     */
    fun putBoolean(key: String, value: Boolean) {
        prefs.edit().putBoolean(key, value).apply()
    }
    
    /**
     * 获取布尔值
     */
    fun getBoolean(key: String, defaultValue: Boolean = false): Boolean {
        return prefs.getBoolean(key, defaultValue)
    }
    
    /**
     * 存储整数
     */
    fun putInt(key: String, value: Int) {
        prefs.edit().putInt(key, value).apply()
    }
    
    /**
     * 获取整数
     */
    fun getInt(key: String, defaultValue: Int = 0): Int {
        return prefs.getInt(key, defaultValue)
    }
    
    /**
     * 存储长整数
     */
    fun putLong(key: String, value: Long) {
        prefs.edit().putLong(key, value).apply()
    }
    
    /**
     * 获取长整数
     */
    fun getLong(key: String, defaultValue: Long = 0L): Long {
        return prefs.getLong(key, defaultValue)
    }
    
    /**
     * 存储浮点数
     */
    fun putFloat(key: String, value: Float) {
        prefs.edit().putFloat(key, value).apply()
    }
    
    /**
     * 获取浮点数
     */
    fun getFloat(key: String, defaultValue: Float = 0f): Float {
        return prefs.getFloat(key, defaultValue)
    }
    
    /**
     * 存储字符串集合
     */
    fun putStringSet(key: String, value: Set<String>) {
        prefs.edit().putStringSet(key, value).apply()
    }
    
    /**
     * 获取字符串集合
     */
    fun getStringSet(key: String, defaultValue: Set<String> = emptySet()): Set<String> {
        return prefs.getStringSet(key, defaultValue) ?: defaultValue
    }
    
    /**
     * 检查是否包含指定键
     */
    fun contains(key: String): Boolean {
        return prefs.contains(key)
    }
    
    /**
     * 移除指定键的数据
     */
    fun remove(key: String) {
        prefs.edit().remove(key).apply()
    }
    
    /**
     * 清除所有数据
     */
    fun clear() {
        prefs.edit().clear().apply()
    }
    
    /**
     * 保存用户登录状态
     */
    fun saveLoginState(token: String, userId: Int) {
        prefs.edit()
            .putString(Constants.PREF_AUTH_TOKEN, token)
            .putInt(Constants.PREF_USER_ID, userId)
            .putBoolean(Constants.PREF_IS_LOGGED_IN, true)
            .commit()
    }

    fun saveUserJson(json: String) {
        putString(Constants.PREF_USER_JSON, json)
    }

    fun getUserJson(): String = getString(Constants.PREF_USER_JSON, "")

    fun getPinnedSessionIds(): List<Int> {
        return getStringSet(Constants.PREF_PINNED_SESSIONS).mapNotNull { it.toIntOrNull() }
    }

    fun savePinnedSessionIds(ids: List<Int>) {
        putStringSet(Constants.PREF_PINNED_SESSIONS, ids.map { it.toString() }.toSet())
    }

    fun getMutedSessionIds(): Set<Int> {
        return getStringSet(Constants.PREF_MUTED_SESSIONS).mapNotNull { it.toIntOrNull() }.toSet()
    }

    fun saveMutedSessionIds(ids: Set<Int>) {
        putStringSet(Constants.PREF_MUTED_SESSIONS, ids.map { it.toString() }.toSet())
    }
    
    /**
     * 清除用户登录状态
     */
    fun clearLoginState() {
        remove(Constants.PREF_AUTH_TOKEN)
        remove(Constants.PREF_USER_ID)
        remove(Constants.PREF_USER_JSON)
        putBoolean(Constants.PREF_IS_LOGGED_IN, false)
    }
    
    /**
     * 检查用户是否已登录
     */
    fun isLoggedIn(): Boolean {
        return getBoolean(Constants.PREF_IS_LOGGED_IN, false)
    }
}