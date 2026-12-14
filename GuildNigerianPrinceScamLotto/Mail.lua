-- Guild Nigerian Prince Scam Lotto: the mailbox side
-- Scans the inbox for lotto mail, takes the gold one mail at a time, and turns
-- it into tickets. Taking the gold is what marks a mail as counted, so a mail
-- can never be counted twice. Also fills in the send form for payouts.

local ADDON, ns = ...

local Money = ns.Money
local Say = ns.Say

local mailOpen = false
local busy          -- the mail we're taking gold from right now
local failures = {} -- mail key -> tries, so a stuck mail can't loop forever
local scanQueued = false

function ns.MailOpen() return mailOpen end

local function IsLotto(subject)
    local kw = (ns.db.keyword or "lotto"):lower()
    return subject and kw ~= "" and subject:lower():find(kw, 1, true) ~= nil
end
ns.IsLotto = IsLotto

local function MailKey(sender, subject, money)
    return (sender or "?") .. "|" .. (subject or "") .. "|" .. (money or 0)
end

-- Finish the take we're waiting on, if the gold arrived.
local function Settle(force)
    if not busy then return end
    local gained = GetMoney() - busy.before
    local done = gained >= busy.money
    if not done and force then
        -- PLAYER_MONEY can be missed: check whether the mail is now empty
        local _, _, sender, subject, money = GetInboxHeaderInfo(busy.index)
        if sender and ns.ShortName(sender) == busy.sender and subject == busy.subject and (money or 0) == 0 then
            done = true
        end
    end
    if done then
        local b = busy
        busy = nil
        failures[b.key] = nil
        ns.Credit(b.sender, b.money, "mail")
        C_Timer.After(0.4, function() ns.ProcessInbox() end)
    elseif force then
        failures[busy.key] = (failures[busy.key] or 0) + 1
        if failures[busy.key] >= 3 then
            Say("Couldn't take the gold from " .. busy.sender .. "'s lotto mail after 3 tries. Take it by hand and /lotto add them.")
        end
        busy = nil
        C_Timer.After(1, function() ns.ProcessInbox() end)
    end
end

function ns.ProcessInbox()
    if not mailOpen or busy or not ns.db or not ns.db.autoTake then return end
    if ns.db.guildOnly and not ns.RosterReady() then
        ns.RequestRoster() -- OnRosterReady comes back here
        return
    end

    local n = GetInboxNumItems() or 0
    for i = 1, n do
        local _, _, sender, subject, money, cod, _, _, _, wasReturned, _, _, isGM = GetInboxHeaderInfo(i)
        if sender and (money or 0) > 0 and (cod or 0) == 0 and not wasReturned and not isGM and IsLotto(subject) then
            local name = ns.ShortName(sender)
            local key = MailKey(name, subject, money)
            if (failures[key] or 0) < 3 then
                if ns.db.guildOnly and not ns.IsGuildie(name) and not ns.IsAllowed(name) then
                    ns.Flag(name, money, subject)
                else
                    busy = { index = i, sender = name, subject = subject, money = money,
                             before = GetMoney(), key = key }
                    TakeInboxMoney(i)
                    C_Timer.After(5, function() Settle(true) end)
                    return
                end
            end
        end
    end
end

function ns.OnRosterReady()
    if mailOpen and not busy then ns.ProcessInbox() end
end

local function QueueScan()
    if scanQueued then return end
    scanQueued = true
    C_Timer.After(0.5, function()
        scanQueued = false
        ns.ProcessInbox()
    end)
end

-------------------------------------------------------------------------------
-- Payouts: fill in the send mail form, you press Send
-------------------------------------------------------------------------------

local pendingPay -- place number waiting for MAIL_SEND_SUCCESS
local lastRecipient
if hooksecurefunc and SendMail then
    hooksecurefunc("SendMail", function(recipient) lastRecipient = recipient end)
end

function ns.PayWinner(place)
    local r = ns.LastDraw()
    local w = r and r.winners[place]
    if not w then return end
    if not mailOpen then Say("Open a mailbox first, then hit Pay.") return end
    if w.paid then Say(w.name .. " is already marked paid.") return end
    if GetMoney() < w.prize + 30 then
        Say("You're " .. Money(w.prize + 30 - GetMoney()) .. " short. Awkward. Maybe empty the guild bank cut back out?")
        return
    end

    -- Switch to the Send Mail tab
    if MailFrameTab2 and MailFrameTab2.Click then MailFrameTab2:Click()
    elseif MailFrameTab_OnClick then MailFrameTab_OnClick(nil, 2) end

    if SendMailNameEditBox then SendMailNameEditBox:SetText(w.name) end
    if SendMailSubjectEditBox then
        SendMailSubjectEditBox:SetText("Lotto winnings: " .. ns.PLACES[place] .. " place!")
    end
    local body = SendMailBodyEditBox or (MailEditBox and MailEditBox.GetEditBox and MailEditBox:GetEditBox())
    if body and body.SetText then
        body:SetText(string.format("Congratulations! Your %d ticket%s won %s place in the guild lotto. " ..
            "The Prince always pays (this time). Enjoy your %s!", w.tickets, w.tickets == 1 and "" or "s",
            ns.PLACES[place], Money(w.prize)))
    end
    if SendMailSendMoneyButton and SendMailSendMoneyButton.Click then SendMailSendMoneyButton:Click() end
    if SendMailMoney and MoneyInputFrame_SetCopper then
        MoneyInputFrame_SetCopper(SendMailMoney, w.prize)
    else
        if SetSendMailMoney then SetSendMailMoney(w.prize) end
    end
    pendingPay = place
    lastRecipient = nil
    Say(string.format("Mail to %s for %s is filled in. Check it and hit Send.", w.name, Money(w.prize)))
end

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------

local ev = CreateFrame("Frame")
ev:RegisterEvent("MAIL_SHOW")
ev:RegisterEvent("MAIL_CLOSED")
ev:RegisterEvent("MAIL_INBOX_UPDATE")
ev:RegisterEvent("PLAYER_MONEY")
ev:RegisterEvent("MAIL_SEND_SUCCESS")
ev:RegisterEvent("MAIL_FAILED")
ev:SetScript("OnEvent", function(_, event)
    if not ns.db then return end
    if event == "MAIL_SHOW" then
        mailOpen = true
        busy = nil
        wipe(failures)
        ns.RequestRoster()
        if CheckInbox then CheckInbox() end
        QueueScan()
        if ns.RefreshUI then ns.RefreshUI() end
    elseif event == "MAIL_CLOSED" then
        mailOpen = false
        busy = nil
        pendingPay = nil
        if ns.RefreshUI then ns.RefreshUI() end
    elseif event == "MAIL_INBOX_UPDATE" then
        if busy then Settle(false) else QueueScan() end
    elseif event == "PLAYER_MONEY" then
        if busy then Settle(false) end
    elseif event == "MAIL_SEND_SUCCESS" then
        if pendingPay then
            local r = ns.LastDraw()
            local w = r and r.winners[pendingPay]
            local to = (ns.ShortName(lastRecipient) or ""):lower()
            if w and to ~= "" and to ~= w.name:lower() then
                return -- some other mail went out; still waiting on the payout
            end
            if w then
                ns.MarkPaid(pendingPay, true)
                Say(w.name .. " has been paid " .. Money(w.prize) .. ". The Prince keeps his word.")
            end
            pendingPay = nil
        end
    elseif event == "MAIL_FAILED" then
        pendingPay = nil
    end
end)
