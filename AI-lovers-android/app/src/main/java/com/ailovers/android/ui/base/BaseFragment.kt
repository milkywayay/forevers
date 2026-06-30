package com.ailovers.android.ui.base

import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import androidx.fragment.app.Fragment
import androidx.viewbinding.ViewBinding
import com.ailovers.android.utils.showToast

/**
 * 基础Fragment类，所有Fragment都应该继承此类
 */
abstract class BaseFragment<VB : ViewBinding> : Fragment() {
    
    private var _binding: VB? = null
    protected val binding get() = _binding!!
    
    /**
     * 获取ViewBinding实例
     */
    abstract fun getViewBinding(inflater: LayoutInflater, container: ViewGroup?): VB
    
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
    
    override fun onCreateView(
        inflater: LayoutInflater,
        container: ViewGroup?,
        savedInstanceState: Bundle?
    ): View? {
        _binding = getViewBinding(inflater, container)
        return binding.root
    }
    
    override fun onViewCreated(view: View, savedInstanceState: Bundle?) {
        super.onViewCreated(view, savedInstanceState)
        
        initViews()
        initObservers()
        initListeners()
        initData()
    }
    
    override fun onDestroyView() {
        super.onDestroyView()
        _binding = null
    }
    
    /**
     * 显示加载中
     */
    open fun showLoading() {
        // 子类可以重写此方法，实现自己的加载中UI
        (activity as? BaseActivity<*>)?.showLoading()
    }
    
    /**
     * 隐藏加载中
     */
    open fun hideLoading() {
        // 子类可以重写此方法，隐藏加载中UI
        (activity as? BaseActivity<*>)?.hideLoading()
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