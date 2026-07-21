package com.ailovers.android.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.ailovers.android.ui.auth.AuthViewModel
import com.ailovers.android.ui.auth.LoginScreen
import com.ailovers.android.ui.main.MainScreen

@Composable
fun AppRoot() {
    val authViewModel: AuthViewModel = viewModel()
    val state by authViewModel.uiState.collectAsStateWithLifecycle()

    when {
        state.isLoading && !state.isAuthenticated && state.currentUser == null -> {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                CircularProgressIndicator()
            }
        }
        state.isAuthenticated -> {
            MainScreen(authViewModel = authViewModel)
        }
        else -> {
            LoginScreen(authViewModel)
        }
    }
}
