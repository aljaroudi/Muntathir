package com.aljaroudi.muntathir.ui.components

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import com.aljaroudi.muntathir.R

/**
 * Search that takes over the top app bar: the title becomes a field, Up closes the search, and with [matches]
 * set the actions step through matches in the page (find in page). Without [matches] the screen shows its own
 * results below the bar.
 */
class TopBarSearch(
    val query: String,
    val onQuery: (String) -> Unit,
    val placeholder: String,
    val onClose: () -> Unit,
    val onSubmit: () -> Unit = {},
    val matches: Int? = null,
    val current: Int = 0,
    val onPrevious: () -> Unit = {},
    val onNext: () -> Unit = {},
)

/** The search field in the app bar's title slot; focused when it opens. */
@Composable
internal fun TopBarSearchField(search: TopBarSearch) {
    val focus = remember { FocusRequester() }
    val focusManager = LocalFocusManager.current
    LaunchedEffect(Unit) { focus.requestFocus() }
    TextField(
        value = search.query,
        onValueChange = search.onQuery,
        placeholder = { Text(search.placeholder, maxLines = 1) },
        trailingIcon = {
            if (search.query.isNotEmpty()) {
                IconButton(onClick = { search.onQuery("") }) {
                    Icon(Icons.Outlined.Close, stringResource(R.string.clear_search))
                }
            }
        },
        singleLine = true,
        textStyle = MaterialTheme.typography.bodyLarge,
        colors =
            TextFieldDefaults.colors(
                focusedContainerColor = Color.Transparent,
                unfocusedContainerColor = Color.Transparent,
                disabledContainerColor = Color.Transparent,
                focusedIndicatorColor = Color.Transparent,
                unfocusedIndicatorColor = Color.Transparent,
                disabledIndicatorColor = Color.Transparent,
            ),
        keyboardOptions =
            KeyboardOptions(
                capitalization = KeyboardCapitalization.None,
                autoCorrectEnabled = false,
                imeAction = ImeAction.Search,
            ),
        keyboardActions =
            KeyboardActions(onSearch = {
                focusManager.clearFocus()
                search.onSubmit()
            }),
        modifier = Modifier.fillMaxWidth().focusRequester(focus).testTag("search-field"),
    )
}

/** Match count and previous/next, for find in page. */
@Composable
internal fun TopBarSearchActions(search: TopBarSearch) {
    val matches = search.matches ?: return
    if (search.query.isNotBlank()) {
        Text(
            if (matches == 0) "0" else "${search.current + 1} / $matches",
            style = MaterialTheme.typography.labelLarge.copy(fontFeatureSettings = "tnum"),
            modifier = Modifier.padding(horizontal = 4.dp).testTag("find-count"),
        )
    }
    IconButton(onClick = search.onPrevious, enabled = matches > 0, modifier = Modifier.testTag("find-previous")) {
        Icon(Icons.Filled.KeyboardArrowUp, stringResource(R.string.previous_sermon_match))
    }
    IconButton(onClick = search.onNext, enabled = matches > 0, modifier = Modifier.testTag("find-next")) {
        Icon(Icons.Filled.KeyboardArrowDown, stringResource(R.string.next_sermon_match))
    }
}
