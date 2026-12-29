// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
export 'mp_picture_output_native.dart'
    if (dart.library.js_interop) 'mp_picture_output_web.dart';
