/// emkit - 环信 UIKit 5.x Flutter 一期正式版
library;

// 核心扩展原语（Op / Intent / Flow / Session / NavAdapter）
export 'src/op.dart';
export 'src/step_result.dart';
export 'src/flow.dart';
export 'src/session.dart';
export 'src/flow_event.dart';
export 'src/intent.dart';
export 'src/nav_adapter.dart';

// 自动生成的最新 Catalog 常量与实体模型（隐藏与 Flutter 同名的 ConnectionState，通过别名导出）
export 'src/generated/catalog.dart' hide ConnectionState;
export 'src/generated/catalog.dart' show ConnectionState;

// 一期核心引擎：EmKit 单例、数据层、事件总线、插件机制、动作与扩展点
export 'src/core/em_action.dart';
export 'src/core/em_event_bus.dart';
export 'src/core/em_plugin.dart';
export 'src/core/em_data_layer.dart';
export 'src/core/em_kit.dart';

// 一期 & 二期内置插件
export 'src/plugins/builtin_plugins.dart';
export 'src/plugins/phase2_builtin_plugins.dart';

// 一期 & 二期核心 Flutter Widget 页面与主题组件
export 'src/utils/contact_index_helper.dart';
export 'src/ui/em_theme.dart';
export 'src/ui/em_rich_bubbles.dart';
export 'src/ui/em_composer_plus_grid.dart';
export 'src/ui/em_conversation_list_page.dart';
export 'src/ui/em_chat_page.dart';
export 'src/ui/em_contact_pages.dart';
export 'src/ui/em_group_pages.dart';
export 'src/ui/em_step_pages.dart';
export 'src/ui/em_phase2_pages.dart';
export 'src/ui/em_kit_host.dart';

// 保留早期 Spike 兼容导出（不破坏历史测试）
export 'src/kit.dart';
export 'src/fake_sdk.dart';
export 'src/contact_data.dart';
export 'src/contact_ops.dart';
export 'src/pages/group_detail_page.dart';
export 'src/pages/user_profile_page.dart';
export 'src/pages/request_compose_page.dart';
