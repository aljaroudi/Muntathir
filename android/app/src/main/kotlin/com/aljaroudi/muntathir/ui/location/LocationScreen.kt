package com.aljaroudi.muntathir.ui.location

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.aljaroudi.muntathir.R
import com.aljaroudi.muntathir.ui.components.ScreenScaffold
import com.aljaroudi.muntathir.ui.settings.SwitchRow

/** Location from Today's empty state or Settings. */
@Composable
fun LocationScreen(
    onBack: (() -> Unit)?,
    modifier: Modifier = Modifier,
) {
    ScreenScaffold(R.string.location, modifier, onBack) { padding ->
        val viewModel = hiltViewModel<DeviceLocationViewModel>()
        val automatic by viewModel.automatic.collectAsStateWithLifecycle()
        Column(Modifier.padding(padding).verticalScroll(rememberScrollState())) {
            DeviceLocationSection(viewModel, Modifier.padding(24.dp))
            SwitchRow(
                stringResource(R.string.automatically_update_location),
                automatic,
                tag = "automatic-location",
                onChange = viewModel::setAutomatic,
            )
            Text(
                stringResource(R.string.checks_for_changes_when_you_open_the_app),
                Modifier.padding(horizontal = 16.dp),
                style = MaterialTheme.typography.bodySmall,
            )
        }
    }
}
