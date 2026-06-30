package com.ailovers.android.ui.base

import androidx.lifecycle.LiveData
import androidx.lifecycle.MutableLiveData
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.ailovers.android.utils.Resource
import kotlinx.coroutines.CoroutineExceptionHandler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import retrofit2.Response
import timber.log.Timber

/**
 * 基础ViewModel类，所有ViewModel都应该继承此类
 */
abstract class BaseViewModel : ViewModel() {
    
    /**
     * 加载状态
     */
    private val _loading = MutableLiveData<Boolean>()
    val loading: LiveData<Boolean> = _loading
    
    /**
     * 错误消息
     */
    private val _error = MutableLiveData<String?>()
    val error: LiveData<String?> = _error
    
    /**
     * 异常处理器
     */
    private val exceptionHandler = CoroutineExceptionHandler { _, throwable ->
        Timber.e(throwable)
        _loading.postValue(false)
        _error.postValue(throwable.message ?: "发生未知错误")
    }
    
    /**
     * 在协程中执行任务
     */
    protected fun launchTask(block: suspend CoroutineScope.() -> Unit) {
        viewModelScope.launch(exceptionHandler) {
            _loading.value = true
            block()
            _loading.value = false
        }
    }
    
    /**
     * 处理API响应
     */
    protected fun <T> handleResponse(response: Response<T>): Resource<T> {
        return if (response.isSuccessful) {
            val body = response.body()
            if (body != null) {
                Resource.success(body)
            } else {
                Resource.error("响应体为空")
            }
        } else {
            val errorMessage = try {
                response.errorBody()?.string() ?: "未知错误"
            } catch (e: Exception) {
                "解析错误响应失败: ${e.message}"
            }
            Resource.error(errorMessage, response.code())
        }
    }
    
    /**
     * 清除错误消息
     */
    fun clearError() {
        _error.value = null
    }
}