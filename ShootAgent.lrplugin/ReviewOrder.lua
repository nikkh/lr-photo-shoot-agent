-- Display order only; never reorder or mutate the authoritative ledger.
local M={}
function M.open(records,currentBatch)
    local entries={}
    for i,r in ipairs(records) do
        if r.status=='Open' then
            local priority=r.proposed~='' and (r.incorrect~='' and 1 or 2) or 3
            entries[#entries+1]={record=r,index=i,priority=priority,
                current=currentBatch~=nil and currentBatch~='' and r.lastBatch==currentBatch}
        end
    end
    table.sort(entries,function(a,b)
        if a.priority~=b.priority then return a.priority<b.priority end
        if a.current~=b.current then return a.current end
        -- Batch identifiers are opaque UUIDs, not sortable timestamps.
        -- For older batches use reverse insertion order as the recency proxy.
        return a.index>b.index
    end)
    local out={}
    for _,e in ipairs(entries) do out[#out+1]=e.record end
    return out
end
return M
