// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

nonisolated protocol CheckoutAPI_SelectionSet: ApolloAPI.SelectionSet & ApolloAPI.RootSelectionSet & Swift.CustomDebugStringConvertible
where Schema == CheckoutAPI.SchemaMetadata {}

nonisolated protocol CheckoutAPI_InlineFragment: ApolloAPI.SelectionSet & ApolloAPI.InlineFragment & Swift.CustomDebugStringConvertible
where Schema == CheckoutAPI.SchemaMetadata {}

nonisolated protocol CheckoutAPI_MutableSelectionSet: ApolloAPI.MutableRootSelectionSet & Swift.CustomDebugStringConvertible
where Schema == CheckoutAPI.SchemaMetadata {}

nonisolated protocol CheckoutAPI_MutableInlineFragment: ApolloAPI.MutableSelectionSet & ApolloAPI.InlineFragment & Swift.CustomDebugStringConvertible
where Schema == CheckoutAPI.SchemaMetadata {}

extension CheckoutAPI {
  typealias SelectionSet = CheckoutAPI_SelectionSet

  typealias InlineFragment = CheckoutAPI_InlineFragment

  typealias MutableSelectionSet = CheckoutAPI_MutableSelectionSet

  typealias MutableInlineFragment = CheckoutAPI_MutableInlineFragment

  nonisolated enum SchemaMetadata: ApolloAPI.SchemaMetadata {
    static let configuration: any ApolloAPI.SchemaConfiguration.Type = SchemaConfiguration.self

    private static let objectTypeMap: [String: ApolloAPI.Object] = [
      "Campaign": CheckoutAPI.Objects.Campaign,
      "Donation": CheckoutAPI.Objects.Donation,
      "Mutation": CheckoutAPI.Objects.Mutation,
      "Query": CheckoutAPI.Objects.Query
    ]

    static func objectType(forTypename typename: String) -> ApolloAPI.Object? {
      objectTypeMap[typename]
    }
  }

  nonisolated enum Objects {}
  nonisolated enum Interfaces {}
  nonisolated enum Unions {}

}