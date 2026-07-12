package com.seqra.mobile.data.remote

import com.seqra.mobile.data.model.ConnectionFailureKind

class SeqraApiException(
    val kind: ConnectionFailureKind,
    message: String,
    cause: Throwable? = null,
) : Exception(message, cause)
