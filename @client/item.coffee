
window.ANIMATION_SPEED_ITEM_EXPANSION = 0.6

window.STAGE1_DELAY = 0
window.STAGE2_DELAY = ANIMATION_SPEED_ITEM_EXPANSION * 1.5
window.STAGE3_DELAY = ANIMATION_SPEED_ITEM_EXPANSION * .5

# window.PROPOSAL_ITEM_SPRING = # 4000 / 800 is decent
#   stiffness: 4000  # 600
#   damping: 800

window.PROPOSAL_ITEM_SPRING = { stiffness: 130, damping: 17 } # 'gentle'

window.PROPOSAL_DESCRIPTION_MAX_HEIGHT_ON_EXPAND = 500

require './item_text'
require './item_opinion'
require './histogram_scores'
htmlToImage = require 'html-to-image'




styles += """
  .prep_for_flip {
    transform-origin: 0px 0px;    
  }

  .proposal_item_animation {
    transition-duration: #{ANIMATION_SPEED_ITEM_EXPANSION}s;
    transition-timing-function: linear;
    transition-delay: 0ms;    
  }

  .ProposalItem, .show-all-proposals {
    position: relative;
  }


  .ProposalItem {
    min-height: 84px;
    list-style: none;    
    padding: 0px;
    margin: 0px 0px 28px 0px;

    top: 0;

    z-index: 1;
  }



  .is_expanded.ProposalItem {
    z-index: 3; /* put it above surrounding ProposalItems */

  } 

  @media #{LAPTOP_MEDIA} {
    .ProposalItem, .show-all-proposals {
      left: calc(-1 * var(--LIST_PADDING_LEFT));
      width: calc(100% + var(--LIST_PADDING_LEFT) + var(--LIST_PADDING_RIGHT) );
    }

    .show_list_title.ProposalItem {
      margin-bottom: 48px;
    }

  }

  @media #{NOT_LAPTOP_MEDIA} {
    .ProposalItem {
      margin-bottom: 64px;
    }

    .show_list_title.ProposalItem {
      margin-bottom: 78px;
    }

  }

  :not(.collapsing):not([data-in-viewport="true"]).is_collapsed.ProposalItem {
    content-visibility: auto; /* Content-visibility can be very expensive. Specifically, React Flip Toolkit
                                 has to call getBoundingClientRect on all Flipped elements to figure out how 
                                 to animate them. content-visibility will prevent the rendering
                                 of out-of-viewport items (as intended!), but this means that getBoundingClientRect
                                 call on an unpainted item will trigger a reflow and style re-calc. *for 
                                 each element*. This creates significant jank in the beginning of an animation
                                 when there are a decent number of out-of-viewport items.  
                                 Note: I've made a forked version of react-flip-trip that almost entirely
                                       eliminates this expense. But content-visibility is also expensive when
                                       scrolling long lists.
                                 */    
  }

  /* When changing list order, content-visibility: auto cuts things off */

  .list_order_event .is_collapsed.ProposalItem {
    content-visibility: visible;
  }
"""



window.ProposalItem = ReactiveComponent
  displayName: 'ProposalItem'

  shouldFlipIgnore: -> 
    !(@local.in_viewport || (@list_order_state_changed && @props.num_proposals < 30))

  shouldFlip: ->
    @local.in_viewport || (@list_order_state_changed && @props.num_proposals < 30)

  expansion_state_updated: ->
    @expansion_state_changed

  onAnimationStart: (el) -> 
    if @expansion_state_updated()
      @animating = true
      direction = if @is_expanded then 'expanding' else 'collapsing'
      el.classList.add "animating-expansion", direction
      el.classList.remove "animation-resting"


  onAnimationDone: (el, dd) ->
    if @expansion_state_updated() || el.classList.contains('animating-expansion')
      direction = if @is_expanded then 'expanding' else 'collapsing'        
      el.classList.remove 'animating-expansion', direction
      el.classList.add "animation-resting"

      # Should only happen if the animation has completed, not if it is interrupted.
      # Otherwise the next animation will be messed up. 
      @animating = false 
      requestAnimationFrame => 
        if !@animating
          @expansion_state_changed = false 
          @list_order_state_changed = false

  componentDidMount : -> @adjustExpansionBasedOnLocAndBackForwardButtons()
  componentDidUpdate : -> @adjustExpansionBasedOnLocAndBackForwardButtons()


  adjustExpansionBasedOnLocAndBackForwardButtons: ->
    # Toggle expand / collapse when the forward and back browser buttons are used, 
    # or for if an item is opened to directly
    loc = bus_fetch('location')
    proposal = bus_fetch @props.proposal

    already_toggling = @refs.proposal_item.classList.contains 'will-expand-toggle'

    if ((!@is_expanded && @props.accessed_by_url) || (@is_expanded && !@props.accessed_by_url)) && !@expansion_intv && !already_toggling && loc.triggered_by != 'toggle_expand'
      @expansion_intv = setInterval => 
        if collapsed_height_initialized[proposal.key]
          # wait to make the update so that we don't continuously trigger layout reflow
          requestAnimationFrame =>

            if ((@is_expanded && !@props.accessed_by_url) || (!@is_expanded && @props.accessed_by_url)) && !already_toggling              
              toggle_expand {proposal}

            clearInterval @expansion_intv
            @expansion_intv = null
      , 10 


  render : ->
    proposal = bus_fetch @props.proposal
    loc = bus_fetch('location') # subscribe to changes


    return if !proposal.name

    @is_expanded = @props.is_expanded

    @expansion_state_changed = (@expansion_state_changed? || @props.accessed_by_url) && @last_expansion != @is_expanded
    @list_order_state_changed = @list_order_state_changed? && @last_list_order != @props.list_order

    @last_expansion = @is_expanded
    @last_list_order = @props.list_order

    local_state = bus_fetch shared_local_key proposal

    FLIPPED 
      key: proposal.key
      flipId: proposal.key
      # stagger: "item-wrapper-#{@props.list_key}"

      shouldInvert: @shouldFlip # still don't know why this needs to be shouldInvert, rather than shouldFlip...
      onStartImmediate: @onAnimationStart
      onComplete: @onAnimationDone

      shouldFlipIgnore: @shouldFlipIgnore


      LI
        ref: 'proposal_item'
        "data-widget": 'ProposalItem'
        key: proposal.key
        className: "ProposalItem #{if @is_expanded then 'is_expanded' else 'is_collapsed'} #{local_state.mode} #{if @props.show_list_title then 'show_list_title' else ''} prep_for_flip"
        "data-name": slugify(proposal.name)

        'data-visibility-name': 'ProposalItem'
        'data-receive-viewport-visibility-updates': 4
        'data-component': @local.key

        id: 'p' + (proposal.slug or "#{proposal.id}").replace('-', '_')  # Initial 'p' is because all ids must begin 
                                                                         # with letter. seeking to hash was failing 
                                                                         # on proposals whose name began with number.
        FLIPPED 
          inverseFlipId: proposal.key
          shouldInvert: @shouldFlip
          shouldFlipIgnore: @shouldFlipIgnore

          DIV 
            className: 'prep_for_flip'

            ProposalItemWrapper
              proposal: @props.proposal
              is_expanded: @is_expanded
              list_key: @props.list_key
              show_list_title: @props.show_list_title
              list_title_color: @props.list_title_color

              shouldFlip: @shouldFlip
              shouldFlipIgnore: @shouldFlipIgnore

              expansion_state_changed: @expansion_state_updated

              hide_scores: @props.hide_scores
              accessed_by_url: @props.accessed_by_url




styles += """
  /* Container for the proposal */

  .proposal-block-container {
    display: flex;
    justify-content: center;
  }

  .is_collapsed .proposal-block-container {
    flex-direction: row;
  }

  .one-col .is_collapsed .proposal-block-container, 
  .is_expanded .proposal-block-container {
    flex-direction: column;
  }

  .proposal-block-wrapper {
    margin-top: 0;
    width: 100%;        
  }

  @media #{NOT_LAPTOP_MEDIA} {
    .proposal-block-wrapper {
      padding-bottom: 14px;
    }
  }


  /* The container for the opinion area */


  .opinion-block-wrapper {
    position: relative;
    z-index: 1;

    top: 10px;  /* move it down so that overflowing avatars don't get chopped off at the top */
  }

  .is_expanded .opinion-block-wrapper {
    margin-bottom: 24px;
    margin-top: 10px;
    padding-right: 0px;
    padding-bottom: 64px;    
  }



  /* The double up arrow at the bottom of an expanded proposal that will collapse the proposal */

  .bottom_closer {
    position: absolute;
    left: calc(50% - 26px);
    bottom: -26px;
    opacity: 0;        
  }

  :not(.expanding).is_expanded .bottom_closer, :not(.expanding).is_expanded .top_closer {
    transition: opacity #{2 * ANIMATION_SPEED_ITEM_EXPANSION}s;    
    opacity: 1;
    display: inline-block;    
  }
  .is_collapsed .bottom_closer, .is_collapsed .top_closer {
    pointer-events: none;
  }


  /* The x on the top right that will collapse the proposal */

  button.top_closer {
    position: absolute;
    top: 3px;
    background-color: var(--focus_color);
    opacity: 0;     
    padding: 7px 13px 95px 96px;   
    border-radius: 23%;
    z-index: -1;
  }

  @media #{LAPTOP_MEDIA} {
    :not(.expanding).is_expanded .top_closer {
      --container_width: calc(var(--HOMEPAGE_WIDTH) + var(--LIST_PADDING_RIGHT) + var(--LIST_PADDING_LEFT) );
      left: calc( ( var(--container_width) + var(--OPINION_BLOCK_WRAPPER_WIDTH) ) / 2 - 139px)
    }
  }

  @media #{NOT_LAPTOP_MEDIA} {
    :not(.expanding).is_expanded .top_closer {
      display: none;
    }
  }



  /* The wrapper for the expanded item */

  .opinion-block-wrapper::after {

    content: "";    
    opacity: 0;

    position: absolute;
    z-index: -1;

    top: 0px;
    height: 100%;

    box-shadow: 0px 0px 0px var(--shadow_dark_25);    

    background-color: var(--bg_item);
    border-radius: 128px;

  }

  @media #{LAPTOP_MEDIA} {
    .opinion-block-wrapper, .opinion-block-wrapper::after {
      --EXPANDED_OPINION_BACKGROUND_GUTTER: 6px;
      --OPINION_BLOCK_WRAPPER_WIDTH: min( 1400px, 100vw - 2 * var(--EXPANDED_OPINION_BACKGROUND_GUTTER) );
    }

    .opinion-block-wrapper::after {
      --container_width: calc(var(--HOMEPAGE_WIDTH) + var(--LIST_PADDING_RIGHT) + var(--LIST_PADDING_LEFT));

      width: var(--OPINION_BLOCK_WRAPPER_WIDTH);
      left: calc( ( var(--container_width) - var(--OPINION_BLOCK_WRAPPER_WIDTH) ) / 2 );
    }

    .crafting .opinion-block-wrapper, .crafting .opinion-block-wrapper::after {
      --OPINION_BLOCK_WRAPPER_WIDTH: min( 2000px, max(95vw, min( 1300px, 100vw - 2 * var(--EXPANDED_OPINION_BACKGROUND_GUTTER) )) );
    }

    .is_expanded .opinion-block-wrapper::after {
      transition: opacity #{.5 * ANIMATION_SPEED_ITEM_EXPANSION}s, box-shadow #{.5 * ANIMATION_SPEED_ITEM_EXPANSION}s, width #{CRAFTING_TRANSITION_SPEED}ms, left #{CRAFTING_TRANSITION_SPEED}ms;
    }

  }  

  @media #{NOT_LAPTOP_MEDIA} {
    .opinion-block-wrapper::after {
      width: 100%;
      left: 0;
      border-radius: 64px;
    }
  }  


  .is_expanded .opinion-block-wrapper::after {
    opacity: 1;
    box-shadow: 0px 0px 3px var(--shadow_dark_25);    
    transition: opacity #{.5 * ANIMATION_SPEED_ITEM_EXPANSION}s, box-shadow #{.5 * ANIMATION_SPEED_ITEM_EXPANSION}s;

  }

  .is_expanded:not(.flipping) .opinion-block-wrapper::after {
    background-image: linear-gradient(180deg, var(--bg_item_separator) 75px, var(--bg_item) 150px, var(--bg_item) 90%, var(--bg_item_separator) 96%);
  }


  .custom-shape-divider-top-1664224812 {
    pointer-events: none;
    position: absolute;
    top: -39px;
    left: 0;
    width: 100%;
    overflow: hidden;
    line-height: 0;
  }

  .custom-shape-divider-top-1664224812 svg {
    position: relative;
    display: block;
    width: calc(100% + 1.3px);
    height: 39px;
    transform: scaleY(-1);
    filter: drop-shadow(0px 1px 1px var(--shadow_dark_15));  /* fiddly */  
  }

  .is_expanded:not(.expanding) .custom-shape-divider-top-1664224812 svg {
    filter: drop-shadow(0px 0px 1px var(--shadow_dark_25)); /* fiddly */
  }
  .custom-shape-divider-top-1664224812 .shape-fill {
      fill: var(--bg_item_separator);
  }


"""


ProposalItemWrapper = ReactiveComponent
  displayName: 'ProposalItemWrapper'

  render: ->
    proposal = bus_fetch @props.proposal
    subdomain = bus_fetch '/subdomain'
    # show_proposal_scores = !@props.hide_scores && customization('show_proposal_scores', proposal, subdomain) && WINDOW_WIDTH() > 955

    DIV 
      className: "proposal-block-container"

      FLIPPED
        flipId: "proposal-block-#{proposal.key}"
        # stagger: "content-#{@props.list_key}"
        shouldFlip: @props.shouldFlip
        shouldFlipIgnore: @props.shouldFlipIgnore
        # delayUntil: proposal.key

        DIV 
          className: 'proposal-block-wrapper prep_for_flip'

          FLIPPED 
            inverseFlipId: "proposal-block-#{proposal.key}"
            shouldInvert: @props.shouldFlip
            shouldFlipIgnore: @props.shouldFlipIgnore

            DIV 
              className: 'prep_for_flip' # annoying empty DIV because FLIPPED doesn't seem to transfer to a new component

              ProposalBlock
                proposal: proposal.key
                accessed_by_url: @props.accessed_by_url
                is_expanded: @props.is_expanded
                list_key: @props.list_key
                show_list_title: @props.show_list_title
                list_title_color: @props.list_title_color
                shouldFlip: @props.shouldFlip
                shouldFlipIgnore: @props.shouldFlipIgnore
                expansion_state_changed: @props.expansion_state_changed

      DIV 
        className: "proposal-slidergram-spacing"


      FLIPPED
        flipId: "opinion-block-#{proposal.key}"
        # stagger: "content-#{@props.list_key}"
        shouldFlip: @props.shouldFlip
        shouldFlipIgnore: @props.shouldFlipIgnore
        # delayUntil: proposal.key

        DIV 
          id: "opinion-block-#{proposal.key}"
          className: 'prep_for_flip opinion-block-wrapper'

          if @props.is_expanded
            DIV 
              role: 'presentation'
              'aria-hidden': true
              className: "custom-shape-divider-top-1664224812"
              dangerouslySetInnerHTML: __html: """
                <svg data-name="Layer 1" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1200 120" preserveAspectRatio="none">
                    <path d="M649.97 0L550.03 0 599.91 54.12 649.97 0z" class="shape-fill"></path>
                </svg>
                """

          FLIPPED 
            inverseFlipId: "opinion-block-#{proposal.key}"
            shouldInvert: @props.shouldFlip
            shouldFlipIgnore: @props.shouldFlipIgnore

            DIV 
              className: 'prep_for_flip' # annoying empty DIV because FLIPPED doesn't seem to transfer to a new component

              OpinionBlock
                proposal: proposal.key
                is_expanded: @props.is_expanded
                list_key: @props.list_key
                shouldFlip: @props.shouldFlip
                shouldFlipIgnore: @props.shouldFlipIgnore
                hide_scores: @props.hide_scores


          BUTTON 
            className: 'icon bottom_closer'
            "aria-label": translator('engage.collapse_proposal', 'Collapse proposal')
            "inert": if !@props.is_expanded then "true"
            "aria-hidden": if !@props.is_expanded then "true"
            onClick: => 
              toggle_expand
                proposal: bus_fetch @props.proposal

            double_up_icon(40)


          BUTTON 
            className: 'icon top_closer'
            "aria-label": translator('engage.collapse_proposal', 'Collapse proposal')
            "inert": if !@props.is_expanded then "true"
            "aria-hidden": if !@props.is_expanded then "true"            
            onClick: => 
              toggle_expand
                proposal: bus_fetch @props.proposal

            iconX(22, "var(--text_light)")




styles += """
  .ProposalBlock {
    display: flex;
  }

  .proposal-avatar-wrapper {
    flex-grow: 0;
    flex-shrink: 0;
    width: var(--PROPOSAL_AUTHOR_AVATAR_SIZE);
    transition-property: padding-top;    
  }
  .using_bullets .proposal-avatar-wrapper {
    width: 12px;
    padding-top: 2px;
  }
  .is_expanded .using_bullets .proposal-avatar-wrapper {
    padding-top: 9px;
  }

  .proposal-left-spacing {
    /* width: 1px;  // removing the spacing causes a bit of a jump when animating back */
    width: var(--LIST_PADDING_LEFT);
    flex-grow: 0;
    flex-shrink: 0;    
    position: relative;
  }

  .proposal-avatar-spacing {
    width: var(--PROPOSAL_AUTHOR_AVATAR_GUTTER);
    flex-grow: 0;
    flex-shrink: 0;
  }

  .proposal-slidergram-spacing {
    width: var(--PROPOSAL_AUTHOR_AVATAR_SIZE);
    flex-grow: 0;
    flex-shrink: 0;    
  }

  .is_expanded .proposal-slidergram-spacing {
    width: 0;
    height: 0;
  }


  .using_bullets .proposal-avatar-spacing {
    width: var(--PROPOSAL_BULLET_GUTTER);
  }


  .ProposalBlock .avatar, .ProposalBlock .proposal_pic {
    height: var(--PROPOSAL_AUTHOR_AVATAR_SIZE);
    width: var(--PROPOSAL_AUTHOR_AVATAR_SIZE);
    border-radius: 0;  
  }



  .ProposalBlock .proposal-text {
    flex-grow: 1;
    flex-shrink: 1; 
  }


  .ProposalItem .screenshot-menu-button {
    display: none;
  }
  .ProposalItem.is_expanded .screenshot-menu-button {
    display: block;
  }
  .ProposalItem .screenshot-menu {
    display: none;
    min-width: 400px;
  }
  .ProposalItem.is_expanded .screenshot-menu {
    display: block;
  }
  .ProposalBlock .screenshot-menu {
    border: solid 1px black;
    border-radius: 8px;
    background-color: #eeeeee;
    padding: 20px;
    position: absolute;
    z-index: 100;
    box-shadow: 5px 5px 20px #888888;
  }
  .ProposalBlock .screenshot-menu-close {
    position: absolute;
    top: 5px;
    right: 5px;
    cursor: pointer;
  }
  .ProposalBlock .screenshot-image {
    border: solid 1px #888888;
  }
  .ProposalBlock .screenshot-include {
    margin: 5px;
  }
  .ProposalBlock .screenshot-button {
    opacity: 1.0;
    margin: 10px;
    border-radius: 8px;
    border: none;
    padding: 5px;
    background-color: #456ae4;
    color: white;
    font-weight: bold;
  }

"""








# ProposalBlock lays out the avatar/bullet, spacing, and the proposal text block
ProposalBlock = ReactiveComponent
  displayName: 'ProposalBlock'

  should_use_avatar: ->   # icon or bullet
    proposal = bus_fetch @props.proposal
    subdomain = bus_fetch '/subdomain'

    icons = customization('show_proposer_icon', proposal, subdomain)

  render: -> 
    proposal = bus_fetch @props.proposal

    @is_expanded = @props.is_expanded

    icons = @should_use_avatar()


    DIV 
      className: "ProposalBlock #{if !icons then "using_bullets" else ''}"
      "data-widget": 'ProposalBlock'

      DIV 
        className: 'proposal-left-spacing'

        @draw_edit_and_delete()


      FLIPPED  # needed for list-order change
        flipId: "proposal-avatars-#{proposal.key}"
        shouldFlip: @props.shouldFlip
        shouldFlipIgnore: @props.shouldFlipIgnore
        translate: true
        className: 'prep_for_flip'

        DIV 
          className: 'proposal-avatar-wrapper proposal_item_animation'

          @draw_avatar_or_bullet()




      DIV 
        className: "proposal-avatar-spacing"


      DIV 
        className: 'proposal-text'

        ItemText
          accessed_by_url: @props.accessed_by_url
          proposal: proposal.key
          is_expanded: @is_expanded
          list_key: @props.list_key
          show_list_title: @props.show_list_title
          list_title_color: @props.list_title_color
          shouldFlip: @props.shouldFlip
          shouldFlipIgnore: @props.shouldFlipIgnore
          expansion_state_changed: @props.expansion_state_changed

  draw_avatar_or_bullet: ->
    proposal = bus_fetch @props.proposal
    current_user = bus_fetch '/current_user'


    icons = @should_use_avatar()

    DIV 

      style: 
        position: 'relative'
        top: if icons then 7
    
      if icons
        editor = proposal_editor(proposal)

        editor_opinion = _.findWhere proposal.opinions, {user: editor}    
        anonymous = proposal.hide_name  or  editor_opinion?.hide_name

        if proposal.pic 
          IMG
            alt: "Icon associated with this proposal"
            className: 'proposal_pic'
            src: proposal.pic 

        else if editor
          # Person's icon

          Avatar
            key: editor
            user: editor
            img_size: 'large'
            anonymous: anonymous

            style:
              height: "var(--PROPOSAL_AUTHOR_AVATAR_SIZE)"
              width: "var(--PROPOSAL_AUTHOR_AVATAR_SIZE)"

        else # no author specified
          SPAN 
            className: 'empty_pic'
            style: 
              height: "var(--PROPOSAL_AUTHOR_AVATAR_SIZE)"
              width: "var(--PROPOSAL_AUTHOR_AVATAR_SIZE)"
              display: 'inline-block'
              border: "2px dashed var(--brd_light_gray)"
      else
        @props.icon?() or SVG 
          className: 'proposal_bullet'
          key: 'bullet'
          width: 8
          viewBox: '0 0 200 200' 
          CIRCLE cx: 100, cy: 100, r: 80, fill: "var(--bg_dark)"


  draw_edit_and_delete: ->
    proposal = bus_fetch @props.proposal
    subdomain = bus_fetch '/subdomain'
    can_edit = permit('update proposal', proposal, subdomain) > 0

    return SPAN null if !can_edit

    DIV
      className: 'edit_and_delete_block'


      BUTTON 
        className: 'icon'   
        "aria-label": TRANSLATE 'engage.edit_button', 'edit'
        "data-tooltip": TRANSLATE 'engage.edit_button', 'edit'
        style: 
          marginRight: 4
          padding: 0

        onClick: (e) => 
          proposal_editing = bus_fetch('proposal_editing')
          proposal_editing.editing = proposal.key

          proposal_editing.callback = =>
            delete @local.collapsed_title_height
            save @local

          save proposal_editing

          e.stopPropagation()
          e.preventDefault()
          
        edit_icon 18, 18, "var(--text_gray)"

      if permit('delete proposal', proposal, subdomain) > 0
        BUTTON
          className: 'icon'

          "data-tooltip": TRANSLATE 'engage.delete_button', 'delete'
          "aria-label": TRANSLATE 'engage.delete_button', 'delete'

          onClick: => 
            if confirm('Delete this proposal forever?')
              destroy(proposal.key)
              loadPage('/')
          style:
            padding: 0


          trash_icon 18, 18, "var(--text_gray)"



      BUTTON
        className: 'like_link screenshot-menu-button'
        onClick: @toggleScreenshotMenu
        import_icon 20, 20, '#222'
      DIV
        className: 'screenshot-menu'
        style:
          display: 'none'
        DIV
          className: 'screenshot-menu-close'
          onClick: @toggleScreenshotMenu
          'X'
        DIV
          className: 'screenshot-image'
          'Screenshot not available'
        DIV
          className: 'screenshot-include'
          LABEL
            htmlFor: 'includeTitle'
            'Include title'
          INPUT
            type: 'checkbox'
            id: 'includeTitle'
            defaultChecked: true
            onChange: @updateScreenshot
        DIV
          className: 'screenshot-include'
          LABEL
            htmlFor: 'includeMetadata'
            'Include time & counts'
          INPUT
            type: 'checkbox'
            id: 'includeMetadata'
            defaultChecked: false
            onChange: @updateScreenshot
        DIV
          className: 'screenshot-include'
          LABEL
            htmlFor: 'includeOpinions'
            'Include opinions'
          INPUT
            type: 'checkbox'
            id: 'includeOpinions'
            defaultChecked: true
            onChange: @updateScreenshot
        DIV
          className: 'screenshot-include'
          LABEL
            htmlFor: 'includeReasons'
            'Include pros & cons'
          INPUT
            type: 'checkbox'
            id: 'includeReasons'
            defaultChecked: true
            onChange: @updateScreenshot

        BUTTON
          className: 'screenshot-button'
          onClick: (e) ->
            proposalDiv = e.target.closest( '.proposal-block-container' )
            dataUrlState = fetch 'screenshot'
            dataUrl = if dataUrlState  then dataUrlState['data']  else null
            console.info( 'dataUrl=', dataUrl )
            if dataUrl and navigator.clipboard
              navigator.clipboard.write(  [ new ClipboardItem({'image/png': dataUrl}) ]  )
              alert( 'Copied screenshot to clipboard' )
            else
              alert( 'Screenshot copy failed for dataUrl=' + dataUrl )
          'Copy screenshot'
        BUTTON
          className: 'screenshot-button'
          onClick: (e) ->
            proposalItem = e.target.closest( '.ProposalItem' )
            console.info( 'proposalItem=', proposalItem )
            proposalId = proposalItem.id.substring(1).replace('_', '-')
            console.info( 'proposalId=', proposalId )
            pageUrl = new URL( document.location )
            proposalUrl = pageUrl.protocol + '//' + pageUrl.host + '/' + proposalId
            console.info( 'proposalUrl=', proposalUrl )
            if proposalUrl and navigator.clipboard
              navigator.clipboard.writeText( proposalUrl )
              alert( 'Copied URL to clipboard: ' + proposalUrl )
            else
              alert( 'Link copy failed for proposalUrl=' + proposalUrl )
          'Copy link'


  toggleScreenshotMenu: (e) ->
    proposalDiv = e.target.closest( '.proposal-block-container' )
    console.info( 'toggleScreenshotMenu() proposalDiv=', proposalDiv )
    screenshotMenu = proposalDiv.querySelector('.screenshot-menu')
    console.info( 'toggleScreenshotMenu() screenshotMenu=', screenshotMenu )
    screenshotMenu.style.display =  if screenshotMenu.style.display  then null  else 'none'
    if screenshotMenu.style.display != 'none'
      @updateScreenshot(e)


  updateScreenshot: (e) ->
    # Use CSS to hide some elements during screenshot, removing their space as well.
    # Directly access proposal-element class because we do not want to save screenshot-state to proposal on server,
    # we and cannot push it up to proposal-display through @local.
    proposalDiv = e.target.closest( '.proposal-block-container' )
    proposalDiv.classList.add( 'screenshot_in_progress' )

    reasonsDiv = proposalDiv.querySelector('section.reasons_region')
    includeTitleCheckbox = proposalDiv.querySelector('#includeTitle')
    includeMetadataCheckbox = proposalDiv.querySelector('#includeMetadata')
    includeOpinionsCheckbox = proposalDiv.querySelector('#includeOpinions')
    includeReasonsCheckbox = proposalDiv.querySelector('#includeReasons')

    # Use javascript to hide elements based on selected checkboxes.
    # Could screenshot each part with toCanvas(), then merge canvases -- but parts would be poorly aligned.
    opinionsDiv = proposalDiv.querySelector('.Slidergram')
    opinionsDiv.style.display = if includeOpinionsCheckbox.checked  then null  else 'none'
    reasonsDiv = proposalDiv.querySelector('.slow-thought')
    reasonsDiv.style.display = if includeReasonsCheckbox.checked  then null  else 'none'
    titleDiv = proposalDiv.querySelector('.proposal-title-text')
    titleDiv.style.display = if includeTitleCheckbox.checked  then null  else 'none'
    metadataDiv = proposalDiv.querySelector('.proposal-metadata')
    metadataDiv.style.display = if includeMetadataCheckbox.checked  then null  else 'none'
    targetDiv = proposalDiv

    # Use htmlToImage filter-callback to exclude some elements, but keep their space.
    excludeClasses = [ 'avatar', 'proposal-avatar-wrapper', 'opinion-views-container', 'opinion-heading', 'DecisionBoard', \
      'proposal-description-wrapper', 'bottom_closer', 'edit_and_delete_block' ]
    if not includeOpinionsCheckbox.checked
      excludeClasses.push( 'Slidergram' )
    if not includeReasonsCheckbox.checked
      excludeClasses.push( 'slow-thought' )
    if not includeTitleCheckbox.checked
      excludeClasses.push( 'proposal-title-text' )
    if not includeMetadataCheckbox.checked
      excludeClasses.push( 'proposal-metadata' )
    filter = ( htmlElement ) ->
      elementHasClass = ( className ) -> htmlElement?.classList?.contains( className )
      not excludeClasses.some( elementHasClass )

    htmlToImage.toPng( targetDiv, {backgroundColor:'#ffffff', filter:filter} ).then( (dataUrl) =>
      proposalDiv.classList.remove( 'screenshot_in_progress' )
      opinionsDiv.style.display = null
      reasonsDiv.style.display = null
      titleDiv.style.display = null
      metadataDiv.style.display = null

      targetBounds = targetDiv.getBoundingClientRect()
      image = new Image( targetBounds.width, targetBounds.height )
      image.src = dataUrl
      image.style.width = '500px'
      image.style.height = 'auto'

      previewDiv = proposalDiv.querySelector('.screenshot-image')
      previewDiv.replaceChild( image, previewDiv.firstChild )

      dataUrlState = fetch 'screenshot'
      dataUrlState['data'] = dataUrl
      save dataUrlState

    ).catch( (err) =>
      console.warn('htmlToImage.toPng() err=', err)
      proposalDiv.classList.remove( 'screenshot_in_progress' )
      opinionsDiv.style.display = null
      reasonsDiv.style.display = null
      titleDiv.style.display = null
      metadataDiv.style.display = null
    )





styles += """
  .edit_and_delete_block {
    opacity: 0;
    transition: opacity 1s;
    position: absolute;
    padding-top: 12px;
  }

  .is_expanded .edit_and_delete_block, 
  .ProposalItem:hover .edit_and_delete_block,
  .ProposalItem:focus-within .edit_and_delete_block {
    opacity: 1;    
  }

  @media #{LAPTOP_MEDIA} {
    .edit_and_delete_block {
      top: 7px;
      left: 14px;
    }
    .is_expanded .edit_and_delete_block, 
    .ProposalItem:hover .edit_and_delete_block,
    .ProposalItem:focus-within .edit_and_delete_block {
      right: 12px;
      left: auto;
    }

  }  

  @media #{NOT_LAPTOP_MEDIA} {
    .edit_and_delete_block {
      left: calc(var(--PROPOSAL_AUTHOR_AVATAR_SIZE) / 2 - 18px / 2 + 4px);
      top: calc(var(--PROPOSAL_AUTHOR_AVATAR_SIZE) + 6px);
    }

  }  

  .edit_and_delete_block button {
    opacity: .3;
    transition: opacity .6s ease;
  }

  .edit_and_delete_block button:hover,
  .edit_and_delete_block button:focus-within {
    opacity: 1;
  }

"""







styles += """

  .animating-expansion .histoavatars-container {
    content-visibility: visible;
  }

"""



proposal_url = (proposal) ->
  proposal = bus_fetch proposal
  return "/#{proposal.slug}"

window.personal_view_available = (proposal) ->
  proposal = bus_fetch proposal  
  !TABLET_SIZE() && proposal.active && customization('discussion_enabled', proposal) 

window.toggle_expand = ({proposal, ensure_open, prefer_personal_view}) ->
  proposal = bus_fetch proposal

  el = document.querySelector(".proposal-title[data-proposal='#{proposal.key}']")
  list_key = el.closest('.List').getAttribute('data-key')


  expanded_state = bus_fetch "proposal_expansions-#{list_key}"

  return if ensure_open && expanded_state[proposal.key]

  current_user = bus_fetch '/current_user'
  opinion_views = bus_fetch 'opinion_views'
  just_you = opinion_views.active_views['just_you']

  personal_view_preferred = prefer_personal_view || (just_you && current_user.logged_in)

  mode = if personal_view_available(proposal) && personal_view_preferred then 'crafting' else 'results' 

  parent = el.closest('.ProposalItem')

  parent.classList.add 'will-expand-toggle'
  $$.ensureInView el,
    dom_possibly_shifting: true
    extra_height: if !expanded_state[proposal.key] then 4000 else 0
    force: mode == 'crafting'
    speed_mult: .5
    callback: =>
      loc = bus_fetch 'location'
      expanded_state[proposal.key] = !expanded_state[proposal.key]
      parent.classList.remove 'will-expand-toggle'

      if !expanded_state[proposal.key]
        delete expanded_state[proposal.key]

        update_proposal_mode proposal, null
        loadPage "/", (if loc.query_params?.tab then {tab: loc.query_params.tab} else {}), 'toggle_expand'
      
        announceToScreenReader(translator('engage.proposal_collapse_announce', "The proposal has been collapsed"))
      else 
        loadPage proposal_url(proposal), (if loc.query_params?.selected then {selected: loc.query_params.selected} else {}), 'toggle_expand'

        update_proposal_mode proposal, mode

        # document.querySelector("[data-name='#{slugify(proposal.name)}'] .opinion-heading")?.focus()
        announceToScreenReader(translator('engage.proposal_expand_announce', "The proposal has been expanded"))

      save expanded_state


