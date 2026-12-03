import Foundation
import Supabase

/// Client configuration for the Widget Studio Supabase project.
/// The publishable key is intended for client applications; database access
/// remains protected by authenticated sessions, SQL grants, and RLS policies.
enum SupabaseConfiguration {
    static let projectURL = URL(string: "https://kyndvdvefezprwdkhjsk.supabase.co")!
    static let publishableKey = "sb_publishable_aFXlnfOI_uKQ-q4gUAmrMg_8iYKycsj"

    static let client = SupabaseClient(
        supabaseURL: projectURL,
        supabaseKey: publishableKey
    )
}
