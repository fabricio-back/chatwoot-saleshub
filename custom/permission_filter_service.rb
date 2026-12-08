# [custom] Baseado no upstream v4.20.3-fazer-ai.157.
# Agentes veem apenas conversas onde são assignee OU participante (nas inboxes de que são membros),
# a menos que o Super Admin tenha ativado "Agentes veem todas as conversas" para a conta.
class Conversations::PermissionFilterService
  attr_reader :conversations, :user, :account

  # `plan_hint_selective_filter` é passado pelo upstream (Conversations::FilterService e
  # UnreadCounts::FilterQueryCounter) quando há filtro de etiqueta; precisa ser aceito aqui.
  def initialize(conversations, user, account, plan_hint_selective_filter: false)
    @conversations = conversations
    @user = user
    @account = account
    @plan_hint_selective_filter = plan_hint_selective_filter
  end

  def perform
    return conversations if user_role == 'administrator'

    # Quando o Super Admin ativou "Agentes veem todas as conversas" para esta conta
    return conversations if account_allows_agent_see_all?

    accessible_conversations
  end

  private

  def account_allows_agent_see_all?
    (account.custom_attributes || {}).fetch('agent_see_all_conversations', false) == true
  end

  # Agentes veem conversas onde são assignee OU participante (subquery em vez de pluck)
  def accessible_conversations
    participant_subquery = ConversationParticipant
                           .where(user_id: user.id)
                           .select(:conversation_id)

    scope = inbox_scoped_conversations
    scope.where(assignee_id: user.id).or(scope.where(id: participant_subquery))
  end

  def inbox_scoped_conversations
    return hinted_accessible_conversations if @plan_hint_selective_filter

    # GroupAudience: the conversation's own inbox, and for a WhatsApp group every inbox it is on in.
    conversations.through_inboxes(user.inboxes.where(account_id: account.id).select(:id))
  end

  # Mesmas linhas que o filtro por inbox. `inbox_id + 0` evita que o planner percorra a query
  # por um scan de inbox, que ele estima muito mal quando há um filtro seletivo (ex: etiquetas)
  # em contas grandes (CW-7787).
  def hinted_accessible_conversations
    inbox_ids_sql = 'SELECT inbox_members.inbox_id FROM inbox_members
        INNER JOIN inboxes ON inboxes.id = inbox_members.inbox_id
        WHERE inbox_members.user_id = :user_id AND inboxes.account_id = :account_id'
    conversations.where(GroupAudience.sql_through(inbox_ids_sql), user_id: user.id, account_id: account.id)
  end

  def account_user
    @account_user ||= AccountUser.find_by(account_id: account.id, user_id: user.id)
  end

  def user_role
    account_user&.role
  end
end

Conversations::PermissionFilterService.prepend_mod_with('Conversations::PermissionFilterService')
