package com.ailovers.android.ui.base

import android.os.Bundle
import android.view.View
import androidx.appcompat.app.AppCompatActivity
import androidx.viewbinding.ViewBinding
import com.ailovers.android.utils.showToast

/**
 * 基础Activity类，所有Activity都应该继承此类
 */
abstract class BaseActivity<VB : ViewBinding> : AppCompatActivity() {
    
    protected lateinit var binding: VB
    
    /**
     * 获取ViewBinding实例
     */
    abstract fun getViewBinding(): VB
    
    /**
     * 初始化视图
     */
    abstract fun initViews()
    
    /**
     * 初始化观察者
     */
    abstract fun initObservers()
    
    /**
     * 初始化监听器
     */
    open fun initListeners() {}
    
    /**
     * 初始化数据
     */
    open fun initData() {}
    
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        binding = getViewBinding()
        setContentView(binding.root)
        
        initViews()
        initObservers()
        initListeners()
        initData()
    }
    
    /**
     * 显示加载中
     */
    open fun showLoading() {
        // 子类可以重写此方法，实现自己的加载中UI
    }
    
    /**
     * 隐藏加载中
     */
    open fun hideLoading() {
        // 子类可以重写此方法，隐藏加载中UI
    }
    
    /**
     * 显示错误消息
     */
    open fun showError(message: String) {
        showToast(message)
    }
    
    /**
     * 显示/隐藏视图
     */
    protected fun setViewVisibility(view: View, isVisible: Boolean) {
        view.visibility = if (isVisible) View.VISIBLE else View.GONE
    }
}